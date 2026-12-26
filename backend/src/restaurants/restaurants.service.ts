import { Injectable } from '@nestjs/common';
import { DataSource } from 'typeorm';

type ListOptions = { city?: string; postalCode?: string; search?: string; limit?: string };

@Injectable()
export class RestaurantsService {
  constructor(private readonly db: DataSource) {}

  async list(options: ListOptions) {
    const limit = Math.min(Math.max(Number.parseInt(options.limit ?? '20', 10) || 20, 1), 50);
    const values: unknown[] = [];
    const filters = ["r.status = 'approved'", 'rl.is_active = true'];

    if (options.city?.trim()) {
      values.push(options.city.trim());
      filters.push(`LOWER(rl.city) = LOWER($${values.length})`);
    }
    if (options.postalCode?.trim()) {
      values.push(options.postalCode.trim());
      filters.push(`rl.postal_code = $${values.length}`);
    }
    if (options.search?.trim()) {
      values.push(`%${options.search.trim()}%`);
      filters.push(`(r.name ILIKE $${values.length} OR r.description ILIKE $${values.length} OR EXISTS (SELECT 1 FROM unnest(r.cuisine_types) cuisine WHERE cuisine ILIKE $${values.length}))`);
    }
    values.push(limit);

    const rows = await this.db.query(
      `SELECT r.id, r.name, r.slug, r.description, r.cuisine_types AS "cuisineTypes",
              rl.city, rl.state, rl.postal_code AS "postalCode"
       FROM restaurants r
       JOIN LATERAL (
         SELECT city, state, postal_code FROM restaurant_locations
         WHERE restaurant_id = r.id AND is_active = true
         ORDER BY created_at ASC LIMIT 1
       ) rl ON true
       WHERE ${filters.join(' AND ')}
       ORDER BY r.created_at DESC
       LIMIT $${values.length}`,
      values,
    );
    return { items: rows, count: rows.length, limit };
  }

  async menu(id: string) {
    const restaurants = await this.db.query(
      `SELECT id, name, slug, description FROM restaurants WHERE id = $1 AND status = 'approved'`,
      [id],
    );
    if (!restaurants[0]) return { restaurant: null, categories: [] };

    const categories = await this.db.query(
      `SELECT c.id, c.name, c.sort_order AS "sortOrder",
              COALESCE(json_agg(json_build_object(
                'id', m.id, 'name', m.name, 'description', m.description,
                'pricePaise', m.price_paise, 'isVegetarian', m.is_vegetarian,
                'imageUrl', m.image_url
              ) ORDER BY m.name) FILTER (WHERE m.id IS NOT NULL), '[]'::json) AS items
       FROM menu_categories c
       LEFT JOIN menu_items m ON m.category_id = c.id
         AND m.restaurant_id = c.restaurant_id AND m.is_available = true
       WHERE c.restaurant_id = $1 AND c.is_active = true
       GROUP BY c.id
       ORDER BY c.sort_order, c.name`,
      [id],
    );
    return { restaurant: restaurants[0], categories };
  }
}
