import { Injectable, Logger, UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { DataSource } from 'typeorm';
import { App, cert, getApps, initializeApp } from 'firebase-admin/app';
import { Auth, DecodedIdToken, getAuth } from 'firebase-admin/auth';
import { SendvantaMailer } from './sendvanta-mailer.service';

type BitewayUser = { id: string; email: string; full_name: string | null; role: string; status: string };

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);
  private firebaseApp?: App;
  private firebaseAuth?: Auth;

  constructor(
    private readonly db: DataSource,
    private readonly config: ConfigService,
    private readonly mailer: SendvantaMailer,
  ) {}

  private getFirebaseAuth(): Auth {
    if (this.firebaseAuth) return this.firebaseAuth;
    const raw = this.config.get<string>('FIREBASE_SERVICE_ACCOUNT_JSON');
    if (!raw) throw new UnauthorizedException('Firebase Admin is not configured.');
    try {
      const credentials = JSON.parse(raw);
      this.firebaseApp = getApps()[0] ?? initializeApp({ credential: cert(credentials) });
      this.firebaseAuth = getAuth(this.firebaseApp);
      return this.firebaseAuth;
    } catch {
      this.logger.error('Firebase Admin initialization failed. Check the service-account secret.');
      throw new UnauthorizedException('Firebase Admin configuration is invalid.');
    }
  }

  async verifyIdToken(idToken: string): Promise<DecodedIdToken> {
    try {
      return await this.getFirebaseAuth().verifyIdToken(idToken, true);
    } catch {
      throw new UnauthorizedException('Invalid or expired Firebase ID token.');
    }
  }

  async authenticateFirebaseToken(idToken: string) {
    const decoded = await this.verifyIdToken(idToken);
    if (!decoded.uid || !decoded.email || decoded.email_verified !== true) {
      throw new UnauthorizedException('A verified email address is required for Biteway.');
    }
    const name = typeof decoded.name === 'string' ? decoded.name.slice(0, 120) : null;
    const rows = await this.db.query(
      `INSERT INTO users (firebase_uid, email, full_name, role, status)
       VALUES ($1, $2, $3, 'customer', 'active')
       ON CONFLICT (firebase_uid) WHERE firebase_uid IS NOT NULL DO UPDATE
       SET email = EXCLUDED.email,
           full_name = COALESCE(EXCLUDED.full_name, users.full_name),
           updated_at = now()
       RETURNING id, email, full_name, role, status`,
      [decoded.uid, decoded.email, name],
    ) as BitewayUser[];
    const user = rows[0];
    if (!user || user.status !== 'active') throw new UnauthorizedException('This Biteway account is not active.');
    return {
      authenticated: true,
      user: { id: user.id, email: user.email, fullName: user.full_name, role: user.role },
    };
  }

  async authenticateRequestToken(idToken: string) {
    const result = await this.authenticateFirebaseToken(idToken);
    return result.user;
  }

  async sendVerificationEmail(idToken: string) {
    const decoded = await this.verifyIdToken(idToken);
    if (!decoded.email || decoded.email_verified) {
      return { accepted: true, message: 'Email verification is already complete or not required.' };
    }
    const link = await this.getFirebaseAuth().generateEmailVerificationLink(decoded.email, {
      url: this.config.get<string>('FIREBASE_AUTH_CONTINUE_URL', 'http://localhost:3001/auth/complete'),
      handleCodeInApp: true,
    });
    await this.mailer.sendActionEmail({
      to: decoded.email, subject: 'Verify your Biteway email', actionUrl: link, action: 'verify',
    });
    return { accepted: true, message: 'Verification email requested.' };
  }

  async requestPasswordReset(email: string) {
    // Keep the response identical for existing and unknown accounts.
    try {
      const link = await this.getFirebaseAuth().generatePasswordResetLink(email, {
        url: this.config.get<string>('FIREBASE_AUTH_CONTINUE_URL', 'http://localhost:3001/auth/complete'),
        handleCodeInApp: true,
      });
      await this.mailer.sendActionEmail({
        to: email, subject: 'Reset your Biteway password', actionUrl: link, action: 'reset',
      });
    } catch {
      this.logger.warn('Password reset was not completed; account may not exist or email delivery is unavailable.');
    }
    return { accepted: true, message: 'If an account exists for that email, reset instructions will be sent.' };
  }

  async getProfile(userId: string) {
    const rows = await this.db.query(
      'SELECT id, email, full_name, role, status FROM users WHERE id = $1 LIMIT 1',
      [userId],
    ) as BitewayUser[];
    const user = rows[0];
    if (!user || user.status !== 'active') throw new UnauthorizedException('Account not available.');
    return { id: user.id, email: user.email, fullName: user.full_name, role: user.role };
  }
}
