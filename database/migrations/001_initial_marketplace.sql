-- Biteway initial marketplace schema. PostgreSQL 16+.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS citext;

CREATE TABLE users (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
 phone_e164 VARCHAR(16) UNIQUE,
 email CITEXT UNIQUE,
 password_hash TEXT,
 full_name VARCHAR(120),
 role VARCHAR(24) NOT NULL DEFAULT 'customer' CHECK (role IN ('customer','restaurant_owner','delivery_partner','admin')),
 status VARCHAR(24) NOT NULL DEFAULT 'active' CHECK (status IN ('active','suspended','pending_verification')),
 created_at TIMESTAMPTZ NOT NULL DEFAULT now(), updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
 CHECK (phone_e164 IS NOT NULL OR email IS NOT NULL)
);
CREATE TABLE restaurants (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(), owner_user_id UUID NOT NULL REFERENCES users(id),
 name VARCHAR(180) NOT NULL, slug VARCHAR(200) NOT NULL UNIQUE, description TEXT,
 phone_e164 VARCHAR(16), email CITEXT, fssai_number VARCHAR(30),
 status VARCHAR(24) NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','suspended')),
 cuisine_types TEXT[] NOT NULL DEFAULT '{}', created_at TIMESTAMPTZ NOT NULL DEFAULT now(), updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE restaurant_locations (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(), restaurant_id UUID NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
 label VARCHAR(100), address_line TEXT NOT NULL, locality VARCHAR(120), city VARCHAR(120) NOT NULL,
 state VARCHAR(120) NOT NULL, postal_code VARCHAR(10) NOT NULL, latitude NUMERIC(10,7), longitude NUMERIC(10,7),
 is_active BOOLEAN NOT NULL DEFAULT true, created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE menu_categories (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(), restaurant_id UUID NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
 name VARCHAR(100) NOT NULL, sort_order INTEGER NOT NULL DEFAULT 0, is_active BOOLEAN NOT NULL DEFAULT true
);
CREATE TABLE menu_items (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(), restaurant_id UUID NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
 category_id UUID REFERENCES menu_categories(id) ON DELETE SET NULL, name VARCHAR(180) NOT NULL, description TEXT,
 price_paise INTEGER NOT NULL CHECK (price_paise >= 0), is_vegetarian BOOLEAN NOT NULL DEFAULT false,
 is_available BOOLEAN NOT NULL DEFAULT true, image_url TEXT, created_at TIMESTAMPTZ NOT NULL DEFAULT now(), updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE customer_addresses (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(), user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
 label VARCHAR(40), recipient_name VARCHAR(120) NOT NULL, phone_e164 VARCHAR(16) NOT NULL,
 address_line TEXT NOT NULL, locality VARCHAR(120), city VARCHAR(120) NOT NULL, state VARCHAR(120) NOT NULL,
 postal_code VARCHAR(10) NOT NULL, latitude NUMERIC(10,7), longitude NUMERIC(10,7),
 is_default BOOLEAN NOT NULL DEFAULT false, created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE orders (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(), order_number BIGINT GENERATED ALWAYS AS IDENTITY UNIQUE,
 customer_id UUID NOT NULL REFERENCES users(id), restaurant_id UUID NOT NULL REFERENCES restaurants(id),
 delivery_address_id UUID REFERENCES customer_addresses(id) ON DELETE SET NULL,
 status VARCHAR(30) NOT NULL DEFAULT 'placed' CHECK (status IN ('placed','accepted','preparing','ready_for_pickup','picked_up','delivered','cancelled','refunded')),
 currency CHAR(3) NOT NULL DEFAULT 'INR', subtotal_paise INTEGER NOT NULL CHECK (subtotal_paise >= 0),
 delivery_fee_paise INTEGER NOT NULL DEFAULT 0 CHECK (delivery_fee_paise >= 0), tax_paise INTEGER NOT NULL DEFAULT 0 CHECK (tax_paise >= 0),
 discount_paise INTEGER NOT NULL DEFAULT 0 CHECK (discount_paise >= 0), total_paise INTEGER NOT NULL CHECK (total_paise >= 0),
 payment_status VARCHAR(24) NOT NULL DEFAULT 'pending' CHECK (payment_status IN ('pending','authorized','paid','failed','refunded','partially_refunded')),
 customer_note TEXT, created_at TIMESTAMPTZ NOT NULL DEFAULT now(), updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE order_items (
 id UUID PRIMARY KEY DEFAULT gen_random_uuid(), order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
 menu_item_id UUID REFERENCES menu_items(id) ON DELETE SET NULL, item_name_snapshot VARCHAR(180) NOT NULL,
 unit_price_paise INTEGER NOT NULL CHECK (unit_price_paise >= 0), quantity INTEGER NOT NULL CHECK (quantity > 0),
 line_total_paise INTEGER NOT NULL CHECK (line_total_paise >= 0)
);
CREATE INDEX idx_restaurants_status ON restaurants(status);
CREATE INDEX idx_restaurant_locations_city_postal ON restaurant_locations(city, postal_code) WHERE is_active = true;
CREATE INDEX idx_menu_items_restaurant_available ON menu_items(restaurant_id, is_available);
CREATE INDEX idx_addresses_user ON customer_addresses(user_id);
CREATE INDEX idx_orders_customer_created ON orders(customer_id, created_at DESC);
CREATE INDEX idx_orders_restaurant_status ON orders(restaurant_id, status, created_at DESC);
COMMIT;
