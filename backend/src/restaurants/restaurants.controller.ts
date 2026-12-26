import { Controller, Get, NotFoundException, Param, ParseUUIDPipe, Query } from '@nestjs/common';
import { RestaurantsService } from './restaurants.service';

@Controller('restaurants')
export class RestaurantsController {
  constructor(private readonly restaurants: RestaurantsService) {}

  @Get()
  list(
    @Query('city') city?: string,
    @Query('postalCode') postalCode?: string,
    @Query('q') search?: string,
    @Query('limit') limit?: string,
  ) {
    return this.restaurants.list({ city, postalCode, search, limit });
  }

  @Get(':id/menu')
  async menu(@Param('id', new ParseUUIDPipe()) id: string) {
    const result = await this.restaurants.menu(id);
    if (!result.restaurant) throw new NotFoundException('Restaurant not found');
    return result;
  }
}
