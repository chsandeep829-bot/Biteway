import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { FirebaseAuthGuard } from './firebase-auth.guard';
import { SendvantaMailer } from './sendvanta-mailer.service';

@Module({
  imports: [ConfigModule],
  controllers: [AuthController],
  providers: [AuthService, FirebaseAuthGuard, SendvantaMailer],
  exports: [FirebaseAuthGuard, AuthService],
})
export class AuthModule {}
