import { Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from './auth/auth.module';
import { HealthModule } from './health/health.module';
import { RestaurantsModule } from './restaurants/restaurants.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true, envFilePath: ['.env', '../.env'] }),
    TypeOrmModule.forRootAsync({
      imports: [ConfigModule], inject: [ConfigService],
      useFactory: (config: ConfigService) => ({
        type: 'postgres' as const,
        host: config.get<string>('DATABASE_HOST', 'localhost'),
        port: config.get<number>('DATABASE_PORT', 5432),
        username: config.get<string>('DATABASE_USER', 'biteway_app'),
        password: config.get<string>('DATABASE_PASSWORD', 'CHANGE_ME_LOCAL_ONLY'),
        database: config.get<string>('DATABASE_NAME', 'biteway'),
        autoLoadEntities: true, synchronize: false, retryAttempts: 5, retryDelay: 3000,
      }),
    }),
    AuthModule,
    HealthModule,
    RestaurantsModule,
  ],
})
export class AppModule {}
