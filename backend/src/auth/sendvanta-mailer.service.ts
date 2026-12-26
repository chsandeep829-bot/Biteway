import { Injectable, ServiceUnavailableException } from '@nestjs/common';

/**
 * Sendvanta adapter intentionally awaits the owner's API contract.
 * The endpoint, authorization header and JSON payload are not guessed here.
 */
@Injectable()
export class SendvantaMailer {
  async sendActionEmail(_message: {
    to: string;
    subject: string;
    actionUrl: string;
    action: 'verify' | 'reset';
  }): Promise<void> {
    throw new ServiceUnavailableException(
      'Sendvanta delivery is awaiting API configuration. Provide the endpoint, authentication header and request body schema.',
    );
  }
}
