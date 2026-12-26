import { Body, Controller, Get, HttpCode, HttpStatus, Post, Req, UseGuards } from '@nestjs/common';
import { IsEmail, IsString, MinLength } from 'class-validator';
import { AuthService } from './auth.service';
import { FirebaseAuthGuard } from './firebase-auth.guard';

class FirebaseTokenDto {
  @IsString() @MinLength(20) idToken!: string;
}
class PasswordResetDto {
  @IsEmail() email!: string;
}

@Controller('auth')
export class AuthController {
  constructor(private readonly auth: AuthService) {}

  @Post('firebase/session')
  @HttpCode(HttpStatus.OK)
  createSession(@Body() body: FirebaseTokenDto) {
    return this.auth.authenticateFirebaseToken(body.idToken);
  }

  @Post('email/verification')
  @HttpCode(HttpStatus.ACCEPTED)
  sendVerification(@Body() body: FirebaseTokenDto) {
    return this.auth.sendVerificationEmail(body.idToken);
  }

  @Post('password/reset')
  @HttpCode(HttpStatus.ACCEPTED)
  requestPasswordReset(@Body() body: PasswordResetDto) {
    return this.auth.requestPasswordReset(body.email);
  }

  @UseGuards(FirebaseAuthGuard)
  @Get('me')
  me(@Req() request: { user: { id: string; email: string; fullName: string | null; role: string } }) {
    return { user: request.user };
  }
}
