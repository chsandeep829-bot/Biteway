import { Injectable, Logger, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';

@Injectable()
export class SendvantaMailer {
  private readonly logger = new Logger(SendvantaMailer.name);

  constructor(private readonly config: ConfigService) {}

  async sendActionEmail(message: {
    to: string;
    subject: string;
    actionUrl: string;
    action: 'verify' | 'reset';
  }): Promise<void> {
    const baseUrl = (this.config.get<string>('SENDVANTA_API_BASE_URL') || 'https://sendvanta.s-d.us.ci').replace(/\/+$/, '');
    const apiKey = this.config.get<string>('SENDVANTA_API_KEY');
    if (!apiKey) {
      throw new ServiceUnavailableException('Sendvanta is not configured. Set SENDVANTA_API_KEY in the Biteway backend environment.');
    }

    const intro = message.action === 'verify'
      ? 'Please verify your Biteway email address using the secure link below.'
      : 'A password reset was requested for your Biteway account. Use the secure link below to choose a new password.';
    const text = [
      'Hello,',
      '',
      intro,
      '',
      message.actionUrl,
      '',
      'If you did not request this, you can ignore this email.',
      '',
      'Biteway',
    ].join('\n');

    try {
      const response = await fetch(`${baseUrl}/v1/email`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${apiKey}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          to: message.to,
          subject: message.subject,
          text,
        }),
        signal: AbortSignal.timeout(15000),
      });
      if (!response.ok) {
        this.logger.error(`Sendvanta email request failed with HTTP ${response.status}.`);
        throw new ServiceUnavailableException('Sendvanta could not deliver the email. Check the Sendvanta API key and connected Gmail mailbox.');
      }
    } catch (error) {
      if (error instanceof ServiceUnavailableException) throw error;
      this.logger.error('Sendvanta email request failed due to a network or timeout error.');
      throw new ServiceUnavailableException('Sendvanta email delivery is temporarily unavailable.');
    }
  }
}
