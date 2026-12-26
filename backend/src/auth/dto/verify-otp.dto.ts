import { IsString, Length } from 'class-validator';

export class VerifyOtpDto {
  @IsString()
  @Length(10, 16)
  phone!: string;

  @IsString()
  @Length(6, 6)
  otp!: string;
}
