import { BadRequestException, Injectable, InternalServerErrorException, ServiceUnavailableException, TooManyRequestsException, UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import { DataSource } from 'typeorm';
import { createHmac, randomInt, timingSafeEqual } from 'node:crypto';

type UserRow = { id: string; phone_e164: string; full_name: string | null; role: string; status: string };

@Injectable()
export class AuthService {
  private readonly otpSecret: string;

  constructor(
    private readonly dataSource: DataSource,
    private readonly config: ConfigService,
    private readonly jwt: JwtService,
  ) {
    const secret = this.config.get<string>('OTP_HASH_SECRET');
    if (!secret && process.env.NODE_ENV === 'production') {
      throw new Error('OTP_HASH_SECRET must be configured in production');
    }
    this.otpSecret = secret || 'biteway-local-otp-secret-change-before-deploy';
  }

  private normalizePhone(input: string): string {
    const trimmed = input.trim().replace(/[\s()-]/g, '');
    const phone = /^\d{10}$/.test(trimmed) ? `+91${trimmed}` : trimmed;
    if (!/^\+91[6-9]\d{9}$/.test(phone)) {
      throw new BadRequestException('Enter a valid Indian mobile number with country code +91');
    }
    return phone;
  }

  private hashOtp(phone: string, otp: string): string {
    return createHmac('sha256', this.otpSecret).update(`${phone}:${otp}`).digest('hex');
  }

  async requestOtp(rawPhone: string, ipAddress: string) {
    const phone = this.normalizePhone(rawPhone);
    const recent = await this.dataSource.query(
      `SELECT
        COUNT(*) FILTER (WHERE phone_e164 = $1 AND created_at > now() - interval '1 hour')::int AS phone_count,
        COUNT(*) FILTER (WHERE request_ip = $2 AND created_at > now() - interval '1 hour')::int AS ip_count,
        MAX(created_at) FILTER (WHERE phone_e164 = $1) AS last_sent
       FROM auth_otp_challenges
       WHERE created_at > now() - interval '1 hour'`,
      [phone, ipAddress || 'unknown'],
    );
    const limits = recent[0] as { phone_count: number; ip_count: number; last_sent: Date | null };
    if (Number(limits.phone_count) >= 5 || Number(limits.ip_count) >= 15) {
      throw new TooManyRequestsException('OTP request limit reached. Try again later.');
    }
    if (limits.last_sent && Date.now() - new Date(limits.last_sent).getTime() < 60_000) {
      throw new TooManyRequestsException('Please wait 60 seconds before requesting another OTP.');
    }

    const isProduction = process.env.NODE_ENV === 'production';
    const otp = isProduction ? randomInt(0, 1_000_000).toString().padStart(6, '0') : (this.config.get<string>('DEV_OTP_CODE') || '123456');
    const expiresInSeconds = 300;
    await this.dataSource.query(
      `INSERT INTO auth_otp_challenges (phone_e164, otp_hash, expires_at, request_ip)
       VALUES ($1, $2, now() + interval '5 minutes', $3)`,
      [phone, this.hashOtp(phone, otp), ipAddress || 'unknown'],
    );

    if (isProduction) {
      const gatewayUrl = this.config.get<string>('SMS_GATEWAY_URL');
      const gatewayToken = this.config.get<string>('SMS_GATEWAY_TOKEN');
      if (!gatewayUrl || !gatewayToken) {
        throw new ServiceUnavailableException('SMS delivery is not configured yet. Contact the Biteway administrator.');
      }
      try {
        const response = await fetch(gatewayUrl, {
          method: 'POST',
          headers: { 'content-type': 'application/json', authorization: `Bearer ${gatewayToken}` },
          body: JSON.stringify({
            to: phone,
            message: `Your Biteway verification code is ${otp}. It expires in 5 minutes. Do not share this code.`,
          }),
          signal: AbortSignal.timeout(10_000),
        });
        if (!response.ok) throw new Error(`SMS gateway returned HTTP ${response.status}`);
      } catch {
        throw new ServiceUnavailableException('Could not send the verification SMS. Please try again later.');
      }
    }

    return {
      message: 'OTP generated for verification.',
      expiresIn: expiresInSeconds,
      resendAfter: 60,
      ...(isProduction ? {} : { devOtp: otp }),
    };
  }

  async verifyOtp(rawPhone: string, suppliedOtp: string) {
    const phone = this.normalizePhone(rawPhone);
    if (!/^\d{6}$/.test(suppliedOtp)) throw new BadRequestException('Enter the 6-digit OTP.');

    const challenges = await this.dataSource.query(
      `SELECT id, otp_hash, attempts
       FROM auth_otp_challenges
       WHERE phone_e164 = $1 AND consumed_at IS NULL AND expires_at > now()
       ORDER BY created_at DESC LIMIT 1`,
      [phone],
    );
    const challenge = challenges[0] as { id: string; otp_hash: string; attempts: number } | undefined;
    if (!challenge) throw new UnauthorizedException('OTP is invalid or expired.');
    if (Number(challenge.attempts) >= 5) throw new TooManyRequestsException('Too many incorrect attempts. Request a new OTP.');

    const expected = Buffer.from(challenge.otp_hash, 'hex');
    const actual = Buffer.from(this.hashOtp(phone, suppliedOtp), 'hex');
    const matches = expected.length === actual.length && timingSafeEqual(expected, actual);
    if (!matches) {
      await this.dataSource.query('UPDATE auth_otp_challenges SET attempts = attempts + 1 WHERE id = $1', [challenge.id]);
      throw new UnauthorizedException('OTP is invalid or expired.');
    }

    const consumed = await this.dataSource.query(
      `UPDATE auth_otp_challenges SET consumed_at = now()
       WHERE id = $1 AND consumed_at IS NULL AND expires_at > now() RETURNING id`,
      [challenge.id],
    );
    if (!consumed.length) throw new UnauthorizedException('OTP is invalid or expired.');

    const rows = await this.dataSource.query(
      `INSERT INTO users (phone_e164, role, status)
       VALUES ($1, 'customer', 'active')
       ON CONFLICT (phone_e164) DO UPDATE SET updated_at = now()
       RETURNING id, phone_e164, full_name, role, status`,
      [phone],
    );
    const user = rows[0] as UserRow;
    if (user.status !== 'active') throw new UnauthorizedException('This account is not active. Contact Biteway support.');

    const accessToken = await this.jwt.signAsync({ sub: user.id, phone: user.phone_e164, role: user.role });
    return {
      accessToken,
      tokenType: 'Bearer',
      expiresIn: 604800,
      user: { id: user.id, phone: user.phone_e164, fullName: user.full_name, role: user.role },
    };
  }

  async getProfile(userId: string) {
    const rows = await this.dataSource.query(
      'SELECT id, phone_e164, full_name, role, status FROM users WHERE id = $1 LIMIT 1',
      [userId],
    );
    const user = rows[0] as UserRow | undefined;
    if (!user || user.status !== 'active') throw new UnauthorizedException('Account not available.');
    return { id: user.id, phone: user.phone_e164, fullName: user.full_name, role: user.role };
  }
}
