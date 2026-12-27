import { Hono } from 'hono';
import { cors } from 'hono/cors';
import { createRemoteJWKSet, jwtVerify, type JWTPayload } from 'jose';
import { AwsClient } from 'aws4fetch';
import marketplace from './marketplace';

type Bindings = {
  BITEWAY_DB: D1Database;
  B2_ENDPOINT: string;
  B2_REGION: string;
  B2_BUCKET: string;
  B2_KEY_ID: string;
  B2_APPLICATION_KEY: string;
  FIREBASE_PROJECT_ID: string;
  FIREBASE_WEB_API_KEY: string;
  SENDVANTA_API_KEY: string;
  SENDVANTA_API_BASE_URL?: string;
  CORS_ORIGINS?: string;
  FIREBASE_AUTH_CONTINUE_URL?: string;
};

type FirebaseClaims = JWTPayload & {
  user_id?: string;
  email?: string;
  email_verified?: boolean;
  name?: string;
};

type AppEnv = { Bindings: Bindings; Variables: { firebase: FirebaseClaims } };

const app = new Hono<AppEnv>();
const firebaseKeys = createRemoteJWKSet(
  new URL('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com'),
);

app.use('*', async (c, next) => {
  const allowed = (c.env.CORS_ORIGINS || '*').split(',').map((v) => v.trim());
  return cors({
    origin: (origin) => allowed.includes('*') ? '*' : (origin && allowed.includes(origin) ? origin : ''),
    allowMethods: ['GET', 'POST', 'PATCH', 'DELETE', 'OPTIONS'],
    allowHeaders: ['Content-Type', 'Authorization'],
    maxAge: 86400,
  })(c, next);
});

function jsonError(c: any, status: number, message: string) {
  return c.json({ error: message }, status);
}

async function verifyFirebaseToken(token: string, env: Bindings): Promise<FirebaseClaims> {
  const { payload } = await jwtVerify(token, firebaseKeys, {
    issuer: `https://securetoken.google.com/${env.FIREBASE_PROJECT_ID}`,
    audience: env.FIREBASE_PROJECT_ID,
    algorithms: ['RS256'],
  });
  if (!payload.sub || payload.sub.length > 128) throw new Error('Invalid Firebase subject');
  return payload as FirebaseClaims;
}

async function requireFirebase(c: any): Promise<FirebaseClaims | null> {
  const header = c.req.header('Authorization') || '';
  const match = /^Bearer\s+(.+)$/i.exec(header);
  if (!match) return null;
  try {
    const claims = await verifyFirebaseToken(match[1], c.env);
    c.set('firebase', claims);
    return claims;
  } catch {
    return null;
  }
}

async function syncUser(db: D1Database, claims: FirebaseClaims) {
  const uid = String(claims.user_id || claims.sub);
  const email = typeof claims.email === 'string' ? claims.email.toLowerCase() : null;
  const name = typeof claims.name === 'string' ? claims.name.slice(0, 120) : null;
  if (!email || claims.email_verified !== true) throw new Error('A verified email address is required for Biteway.');

  const existing = await db.prepare(
    'SELECT id, firebase_uid, email, full_name, role, status FROM users WHERE firebase_uid = ? OR email = ? LIMIT 1',
  ).bind(uid, email).first<any>();

  if (existing) {
    if (existing.firebase_uid && existing.firebase_uid !== uid) throw new Error('This email is already linked to another sign-in.');
    await db.prepare(
      "UPDATE users SET firebase_uid = ?, email = ?, full_name = COALESCE(?, full_name), updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = ?",
    ).bind(uid, email, name, existing.id).run();
  } else {
    await db.prepare(
      "INSERT INTO users (id, firebase_uid, email, full_name, role, status) VALUES (?, ?, ?, ?, 'customer', 'active')",
    ).bind(crypto.randomUUID(), uid, email, name).run();
  }

  const user = await db.prepare(
    'SELECT id, email, full_name, role, status FROM users WHERE firebase_uid = ? LIMIT 1',
  ).bind(uid).first<any>();
  if (!user || user.status !== 'active') throw new Error('This Biteway account is not active.');
  return { id: user.id as string, email: user.email as string, fullName: user.full_name as string | null, role: user.role as string };
}

async function sendActionEmail(env: Bindings, to: string, subject: string, actionUrl: string, action: 'verify' | 'reset') {
  if (!env.SENDVANTA_API_KEY) throw new Error('Sendvanta is not configured.');
  const base = (env.SENDVANTA_API_BASE_URL || 'https://sendvanta.s-d.us.ci').replace(/\/+$/, '');
  const intro = action === 'verify'
    ? 'Please verify your Biteway email address using the secure link below.'
    : 'A password reset was requested for your Biteway account. Use the secure link below to choose a new password.';
  const response = await fetch(`${base}/v1/emails`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${env.SENDVANTA_API_KEY}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({
      to,
      subject,
      text: ['Hello,', '', intro, '', actionUrl, '', 'If you did not request this, you can ignore this email.', '', 'Biteway'].join('\n'),
    }),
    signal: AbortSignal.timeout(15000),
  });
  if (!response.ok) throw new Error('Sendvanta could not deliver the email.');
}

async function firebaseActionLink(env: Bindings, body: Record<string, unknown>) {
  if (!env.FIREBASE_WEB_API_KEY) throw new Error('FIREBASE_WEB_API_KEY is not configured.');
  const response = await fetch(
    `https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=${encodeURIComponent(env.FIREBASE_WEB_API_KEY)}`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ ...body, returnOobLink: true }),
    },
  );
  const data = await response.json<any>();
  if (!response.ok || typeof data.oobLink !== 'string') throw new Error('Firebase could not create the account action link.');
  return data.oobLink as string;
}

app.get('/api/v1/health', (c) => c.json({ status: 'ok', service: 'biteway-api', storage: 'backblaze-b2', timestamp: new Date().toISOString() }));

app.post('/api/v1/auth/firebase/session', async (c) => {
  try {
    const body = await c.req.json<{ idToken?: string }>();
    if (!body.idToken || typeof body.idToken !== 'string') return jsonError(c, 400, 'idToken is required.');
    const claims = await verifyFirebaseToken(body.idToken, c.env);
    const user = await syncUser(c.env.BITEWAY_DB, claims);
    return c.json({ authenticated: true, user });
  } catch (error) {
    return jsonError(c, 401, error instanceof Error ? error.message : 'Authentication failed.');
  }
});

app.get('/api/v1/auth/me', async (c) => {
  const claims = await requireFirebase(c);
  if (!claims) return jsonError(c, 401, 'Invalid or expired Firebase ID token.');
  try {
    const user = await syncUser(c.env.BITEWAY_DB, claims);
    return c.json({ user });
  } catch {
    return jsonError(c, 401, 'Account not available.');
  }
});

app.delete('/api/v1/account', async (c) => {
  const claims = await requireFirebase(c);
  if (!claims) return jsonError(c, 401, 'Sign in again before deleting your account.');
  const authTime = Number(claims.auth_time || 0);
  const nowSeconds = Math.floor(Date.now() / 1000);
  if (!Number.isFinite(authTime) || authTime <= 0 || nowSeconds - authTime > 300) {
    return jsonError(c, 401, 'For your security, sign in again immediately before deleting your account.');
  }
  if (claims.email_verified !== true) {
    return jsonError(c, 403, 'Verify your email before deleting your account.');
  }

  const firebaseUid = String(claims.user_id || claims.sub);
  const db = c.env.BITEWAY_DB;
  const user = await db.prepare(
    'SELECT id, role, status FROM users WHERE firebase_uid = ? LIMIT 1',
  ).bind(firebaseUid).first<any>();
  if (!user || user.status !== 'active') return jsonError(c, 404, 'Active Biteway customer account not found.');
  if (user.role !== 'customer') {
    return jsonError(c, 403, 'Partner and administrator accounts must be closed through the appropriate support process.');
  }

  const activeOrders = await db.prepare(
    "SELECT COUNT(*) AS count FROM orders WHERE customer_id = ? AND status IN ('placed','accepted','preparing','ready_for_pickup','picked_up')",
  ).bind(user.id).first<any>();
  if (Number(activeOrders?.count || 0) > 0) {
    return jsonError(c, 409, 'You have active orders. Please wait until they are completed or cancelled before deleting your account.');
  }

  const idToken = (c.req.header('Authorization') || '').replace(/^Bearer\\s+/i, '');
  let firebaseResponse: Response;
  try {
    firebaseResponse = await fetch(
      `https://identitytoolkit.googleapis.com/v1/accounts:delete?key=${encodeURIComponent(c.env.FIREBASE_WEB_API_KEY)}`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ idToken }),
        signal: AbortSignal.timeout(12000),
      },
    );
  } catch {
    return jsonError(c, 503, 'Firebase account deletion is temporarily unavailable. No Biteway data was changed.');
  }
  if (!firebaseResponse.ok) {
    let firebaseError = '';
    try {
      const payload = await firebaseResponse.json<any>();
      firebaseError = String(payload?.error?.message || '');
    } catch { /* Keep the public error generic. */ }
    if (firebaseError.includes('TOKEN_EXPIRED') || firebaseError.includes('REQUIRES_RECENT_LOGIN') ||
        firebaseError.includes('INVALID_ID_TOKEN')) {
      return jsonError(c, 401, 'Your sign-in has expired. Sign in again, then retry account deletion.');
    }
    console.error('Firebase account deletion rejected:', firebaseError || firebaseResponse.status);
    return jsonError(c, 502, 'Firebase could not delete the sign-in account. Biteway profile data was not changed.');
  }

  const anonymizedEmail = `deleted+${String(user.id).replace(/[^a-zA-Z0-9_-]/g, '')}@deleted.biteway.invalid`;
  try {
    await db.batch([
      db.prepare(
        "UPDATE users SET firebase_uid = NULL, email = ?, phone_e164 = NULL, full_name = 'Deleted customer', status = 'suspended', updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = ? AND role = 'customer'",
      ).bind(anonymizedEmail, user.id),
      db.prepare('DELETE FROM customer_addresses WHERE user_id = ?').bind(user.id),
      db.prepare('UPDATE orders SET customer_note = NULL WHERE customer_id = ?').bind(user.id),
      db.prepare('UPDATE order_events SET actor_user_id = NULL WHERE actor_user_id = ?').bind(user.id),
    ]);
  } catch (error) {
    console.error('Customer account anonymization failed after Firebase deletion:', error instanceof Error ? error.message : 'unknown');
    return jsonError(c, 500, 'Your sign-in account was deleted, but some Biteway records need support assistance. Contact Biteway support.');
  }

  return c.json({ deleted: true, retainedOrderHistory: true });
});

app.post('/api/v1/auth/email/verification', async (c) => {
  const claims = await requireFirebase(c);
  if (!claims) return jsonError(c, 401, 'Invalid or expired Firebase ID token.');
  if (!claims.email || claims.email_verified === true) return c.json({ accepted: true, message: 'Email verification is already complete or not required.' });
  try {
    const actionUrl = await firebaseActionLink(c.env, {
      requestType: 'VERIFY_EMAIL',
      idToken: c.req.header('Authorization')!.replace(/^Bearer\s+/i, ''),
    });
    await sendActionEmail(c.env, claims.email, 'Verify your Biteway email', actionUrl, 'verify');
    return c.json({ accepted: true, message: 'Verification email requested.' }, 202);
  } catch (error) {
    return jsonError(c, 503, error instanceof Error ? error.message : 'Email delivery failed.');
  }
});

app.post('/api/v1/auth/password/reset', async (c) => {
  try {
    const body = await c.req.json<{ email?: string }>();
    const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return jsonError(c, 400, 'A valid email is required.');
    try {
      const actionUrl = await firebaseActionLink(c.env, {
        requestType: 'PASSWORD_RESET',
        email,
      });
      await sendActionEmail(c.env, email, 'Reset your Biteway password', actionUrl, 'reset');
    } catch {
      // Do not reveal whether an account exists.
    }
    return c.json({ accepted: true, message: 'If an account exists for that email, reset instructions will be sent.' }, 202);
  } catch {
    return jsonError(c, 400, 'Invalid request.');
  }
});

app.get('/api/v1/restaurants', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  const city = c.req.query('city')?.trim();
  const postalCode = c.req.query('postalCode')?.trim();
  const search = c.req.query('q')?.trim();
  const requestedLimit = Number.parseInt(c.req.query('limit') || '20', 10);
  const limit = Math.min(Math.max(Number.isFinite(requestedLimit) ? requestedLimit : 20, 1), 50);

  const where = ["r.status = 'approved'", 'rl.is_active = 1', "(NOT EXISTS (SELECT 1 FROM service_zones WHERE is_active = 1) OR EXISTS (SELECT 1 FROM service_zones z WHERE z.is_active = 1 AND z.postal_code = rl.postal_code))"];
  const values: unknown[] = [];
  if (city) { where.push('LOWER(rl.city) = LOWER(?)'); values.push(city); }
  if (postalCode) { where.push('rl.postal_code = ?'); values.push(postalCode); }
  if (search) {
    where.push("(LOWER(r.name) LIKE LOWER(?) OR LOWER(COALESCE(r.description,'')) LIKE LOWER(?) OR EXISTS (SELECT 1 FROM json_each(r.cuisine_types) c WHERE LOWER(c.value) LIKE LOWER(?)))");
    const term = `%${search}%`;
    values.push(term, term, term);
  }
  values.push(limit);

  const rows = await c.env.BITEWAY_DB.prepare(
    `SELECT r.id, r.name, r.slug, r.description, r.cuisine_types AS cuisineTypes,
            rl.city, rl.state, rl.postal_code AS postalCode, rl.latitude, rl.longitude
     FROM restaurants r
     JOIN restaurant_locations rl ON rl.id = (
       SELECT loc.id FROM restaurant_locations loc
       WHERE loc.restaurant_id = r.id AND loc.is_active = 1
       ORDER BY loc.created_at ASC LIMIT 1
     )
     WHERE ${where.join(' AND ')}
     ORDER BY r.created_at DESC LIMIT ?`,
  ).bind(...values).all<any>();

  const items = (rows.results || []).map((row: any) => ({
    ...row,
    cuisineTypes: JSON.parse(row.cuisineTypes || '[]'),
  }));
  return c.json({ items, count: items.length, limit });
});

app.get('/api/v1/restaurants/:id/menu', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  const id = c.req.param('id');
  const restaurant = await c.env.BITEWAY_DB.prepare(
    "SELECT id, name, slug, description FROM restaurants WHERE id = ? AND status = 'approved'",
  ).bind(id).first<any>();
  if (!restaurant) return jsonError(c, 404, 'Restaurant not found.');

  const result = await c.env.BITEWAY_DB.prepare(
    `SELECT c.id, c.name, c.sort_order AS sortOrder,
       COALESCE(json_group_array(json_object(
         'id', m.id, 'name', m.name, 'description', m.description,
         'pricePaise', m.price_paise, 'isVegetarian', m.is_vegetarian,
         'imageUrl', m.image_url
       )) FILTER (WHERE m.id IS NOT NULL), '[]') AS items
     FROM menu_categories c
     LEFT JOIN menu_items m ON m.category_id = c.id
       AND m.restaurant_id = c.restaurant_id AND m.is_available = 1
     WHERE c.restaurant_id = ? AND c.is_active = 1
     GROUP BY c.id ORDER BY c.sort_order, c.name`,
  ).bind(id).all<any>();

  const categories = (result.results || []).map((row: any) => ({ ...row, items: JSON.parse(row.items || '[]') }));
  const uncategorized = await c.env.BITEWAY_DB.prepare(
    `SELECT id, name, description, price_paise AS pricePaise,
       is_vegetarian AS isVegetarian, image_url AS imageUrl
     FROM menu_items
     WHERE restaurant_id = ? AND category_id IS NULL AND is_available = 1
     ORDER BY name`,
  ).bind(id).all<any>();
  if ((uncategorized.results || []).length > 0) {
    categories.push({ id: null, name: 'Other items', sortOrder: 2147483647, items: uncategorized.results });
  }
  return c.json({ restaurant, categories });
});


async function getAppUser(c: any) {
  const claims = await requireFirebase(c);
  if (!claims) return { error: jsonError(c, 401, 'Sign in with a valid Firebase account first.') };
  try {
    const user = await syncUser(c.env.BITEWAY_DB, claims);
    return { claims, user };
  } catch {
    return { error: jsonError(c, 403, 'Your Biteway account is not available.') };
  }
}

function cleanText(value: unknown, maxLength: number) {
  return typeof value === 'string' ? value.trim().slice(0, maxLength) : '';
}

function normalizeIndianPhone(value: unknown) {
  const raw = cleanText(value, 24).replace(/[\s()-]/g, '');
  if (/^[6-9]\d{9}$/.test(raw)) return '+91' + raw;
  return /^\+[1-9]\d{7,14}$/.test(raw) ? raw : '';
}

app.get('/api/v1/addresses', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  const result = await c.env.BITEWAY_DB.prepare(
    'SELECT id, label, recipient_name AS recipientName, phone_e164 AS phone, address_line AS addressLine, locality, city, state, postal_code AS postalCode, latitude, longitude, is_default AS isDefault, created_at AS createdAt FROM customer_addresses WHERE user_id = ? ORDER BY is_default DESC, created_at DESC',
  ).bind(auth.user.id).all<any>();
  return c.json({ items: (result.results || []).map((row: any) => ({ ...row, isDefault: Boolean(row.isDefault) })) });
});

app.post('/api/v1/addresses', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  let body: Record<string, unknown>;
  try { body = await c.req.json<Record<string, unknown>>(); }
  catch { return jsonError(c, 400, 'A valid JSON address is required.'); }

  const recipientName = cleanText(body.recipientName, 120);
  const phone = normalizeIndianPhone(body.phone);
  const addressLine = cleanText(body.addressLine, 300);
  const locality = cleanText(body.locality, 120);
  const city = cleanText(body.city, 100);
  const state = cleanText(body.state, 100);
  const postalCode = cleanText(body.postalCode, 6);
  const label = cleanText(body.label, 40) || 'Home';
  const latitude = body.latitude == null ? null : Number(body.latitude);
  const longitude = body.longitude == null ? null : Number(body.longitude);
  if ((latitude === null) !== (longitude === null) || (latitude !== null && (longitude === null || !Number.isFinite(latitude) || latitude < -90 || latitude > 90 || !Number.isFinite(longitude) || longitude < -180 || longitude > 180))) return jsonError(c, 400, 'Location coordinates are invalid.');
  if (!recipientName || !phone || !addressLine || !city || !state || !/^\d{6}$/.test(postalCode) || latitude === null || longitude === null) {
    return jsonError(c, 400, 'Provide recipient name, valid phone, address, city, state, 6-digit PIN code and a confirmed map location.');
  }

  const existing = await c.env.BITEWAY_DB.prepare(
    'SELECT COUNT(*) AS count FROM customer_addresses WHERE user_id = ?',
  ).bind(auth.user.id).first<any>();
  const isDefault = body.isDefault === true || Number(existing?.count || 0) === 0;
  const id = crypto.randomUUID();
  const db = c.env.BITEWAY_DB;
  const statements = [];
  if (isDefault) statements.push(db.prepare('UPDATE customer_addresses SET is_default = 0 WHERE user_id = ?').bind(auth.user.id));
  statements.push(db.prepare(
    'INSERT INTO customer_addresses (id, user_id, label, recipient_name, phone_e164, address_line, locality, city, state, postal_code, latitude, longitude, is_default) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
  ).bind(id, auth.user.id, label, recipientName, phone, addressLine, locality || null, city, state, postalCode, latitude, longitude, isDefault ? 1 : 0));
  await db.batch(statements);
  return c.json({ id, label, recipientName, phone, addressLine, locality, city, state, postalCode, latitude, longitude, isDefault }, 201);
});

app.delete('/api/v1/addresses/:id', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  const result = await c.env.BITEWAY_DB.prepare(
    'DELETE FROM customer_addresses WHERE id = ? AND user_id = ?',
  ).bind(c.req.param('id'), auth.user.id).run();
  if (!result.meta.changes) return jsonError(c, 404, 'Address not found.');
  return c.json({ deleted: true });
});

async function findEligibleOffer(db: D1Database, code: string, customerId: string, restaurantId: string, subtotalPaise: number) {
  const offer = await db.prepare(
    `SELECT o.*,
      (SELECT COUNT(*) FROM offer_redemptions r WHERE r.offer_id=o.id) AS usedCount,
      (SELECT COUNT(*) FROM offer_redemptions r WHERE r.offer_id=o.id AND r.customer_id=?) AS userUsedCount
     FROM offers o
     WHERE o.code=? COLLATE NOCASE AND o.is_active=1
       AND (o.restaurant_id IS NULL OR o.restaurant_id=?)
       AND (o.starts_at IS NULL OR o.starts_at<=strftime('%Y-%m-%dT%H:%M:%fZ','now'))
       AND (o.ends_at IS NULL OR o.ends_at>=strftime('%Y-%m-%dT%H:%M:%fZ','now'))
     LIMIT 1`,
  ).bind(customerId, code, restaurantId).first<any>();
  if (!offer) return { error: 'This offer code is invalid, expired or not available for this restaurant.' } as const;
  if (subtotalPaise < Number(offer.min_subtotal_paise)) return { error: `Add items worth ₹${(Number(offer.min_subtotal_paise)/100).toFixed(2)} to use this offer.` } as const;
  if (offer.max_uses != null && Number(offer.usedCount) >= Number(offer.max_uses)) return { error: 'This offer has reached its usage limit.' } as const;
  if (Number(offer.userUsedCount) >= Number(offer.per_user_limit)) return { error: 'You have already used this offer the maximum number of times.' } as const;
  let discount = offer.discount_type === 'percent'
    ? Math.floor(subtotalPaise * Number(offer.discount_value) / 100)
    : Number(offer.discount_value);
  if (offer.max_discount_paise != null) discount = Math.min(discount, Number(offer.max_discount_paise));
  discount = Math.max(0, Math.min(subtotalPaise, discount));
  if (!Number.isSafeInteger(discount) || discount <= 0) return { error: 'This offer does not apply to this order.' } as const;
  return { offer, discountPaise: discount } as const;
}

app.get('/api/v1/offers', async (c) => {
  const restaurantId = cleanText(c.req.query('restaurantId'), 128);
  const result = await c.env.BITEWAY_DB.prepare(
    `SELECT o.id,o.code,o.title,o.description,o.discount_type AS discountType,
      o.discount_value AS discountValue,o.min_subtotal_paise AS minSubtotalPaise,
      o.max_discount_paise AS maxDiscountPaise,o.restaurant_id AS restaurantId,
      o.ends_at AS endsAt
     FROM offers o
     WHERE o.is_active=1 AND (o.restaurant_id IS NULL OR o.restaurant_id=?)
       AND (o.starts_at IS NULL OR o.starts_at<=strftime('%Y-%m-%dT%H:%M:%fZ','now'))
       AND (o.ends_at IS NULL OR o.ends_at>=strftime('%Y-%m-%dT%H:%M:%fZ','now'))
       AND (o.max_uses IS NULL OR (SELECT COUNT(*) FROM offer_redemptions r WHERE r.offer_id=o.id)<o.max_uses)
     ORDER BY o.created_at DESC LIMIT 50`,
  ).bind(restaurantId || '__global__').all<any>();
  return c.json({ items: result.results || [] });
});

app.post('/api/v1/offers/validate', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  let body: any; try { body = await c.req.json(); } catch { return jsonError(c,400,'Invalid JSON.'); }
  const code = cleanText(body.code,32).toUpperCase();
  const restaurantId = cleanText(body.restaurantId,128);
  if (!code || !restaurantId || !Array.isArray(body.items) || body.items.length<1 || body.items.length>30) return jsonError(c,400,'Offer code, restaurant and cart items are required.');
  const ids:string[]=[]; const quantities=new Map<string,number>();
  for (const row of body.items) {
    const id=cleanText(row?.menuItemId,128), quantity=Number(row?.quantity);
    if(!id||!Number.isInteger(quantity)||quantity<1||quantity>20||quantities.has(id)) return jsonError(c,400,'Invalid cart items.');
    ids.push(id); quantities.set(id,quantity);
  }
  const placeholders=ids.map(()=>'?').join(',');
  const rows=await c.env.BITEWAY_DB.prepare('SELECT id,restaurant_id,price_paise,is_available FROM menu_items WHERE id IN ('+placeholders+')').bind(...ids).all<any>();
  if((rows.results||[]).length!==ids.length||(rows.results||[]).some((x:any)=>x.restaurant_id!==restaurantId||!x.is_available)) return jsonError(c,409,'Cart items changed or are unavailable.');
  const subtotal=(rows.results||[]).reduce((sum:number,x:any)=>sum+Number(x.price_paise)*Number(quantities.get(String(x.id))),0);
  const checked=await findEligibleOffer(c.env.BITEWAY_DB,code,auth.user.id,restaurantId,subtotal);
  if('error' in checked && checked.error) return jsonError(c,409,String(checked.error ?? 'Offer cannot be applied.'));
  return c.json({valid:true,code:checked.offer.code,title:checked.offer.title,subtotalPaise:subtotal,discountPaise:checked.discountPaise,totalPaise:subtotal-checked.discountPaise});
});

app.post('/api/v1/orders', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  let body: Record<string, unknown>;
  try { body = await c.req.json<Record<string, unknown>>(); }
  catch { return jsonError(c, 400, 'A valid JSON order is required.'); }

  const addressId = cleanText(body.addressId, 128);
  const paymentMethod = cleanText(body.paymentMethod, 32).toLowerCase() || 'cash_on_delivery';
  const customerNote = cleanText(body.customerNote, 500);
  const offerCode = cleanText(body.offerCode, 32).toUpperCase();
  if (!addressId) return jsonError(c, 400, 'Choose a delivery address.');
  if (paymentMethod !== 'cash_on_delivery') return jsonError(c, 400, 'Only cash on delivery is available at this stage.');
  if (!Array.isArray(body.items) || body.items.length < 1 || body.items.length > 30) {
    return jsonError(c, 400, 'Add between 1 and 30 menu items.');
  }

  const quantities = new Map<string, number>();
  for (const item of body.items) {
    if (!item || typeof item !== 'object') return jsonError(c, 400, 'Invalid order item.');
    const row = item as Record<string, unknown>;
    const menuItemId = cleanText(row.menuItemId, 128);
    const quantity = Number(row.quantity);
    if (!menuItemId || !Number.isInteger(quantity) || quantity < 1 || quantity > 20 || quantities.has(menuItemId)) {
      return jsonError(c, 400, 'Each menu item must have a unique ID and quantity from 1 to 20.');
    }
    quantities.set(menuItemId, quantity);
  }

  const address = await c.env.BITEWAY_DB.prepare(
    'SELECT id, postal_code FROM customer_addresses WHERE id = ? AND user_id = ?',
  ).bind(addressId, auth.user.id).first<any>();
  if (!address) return jsonError(c, 404, 'Delivery address not found.');
  const activeZones = await c.env.BITEWAY_DB.prepare('SELECT COUNT(*) AS count FROM service_zones WHERE is_active = 1').first<any>();
  if (Number(activeZones?.count || 0) > 0) {
    const inZone = await c.env.BITEWAY_DB.prepare('SELECT id FROM service_zones WHERE is_active = 1 AND postal_code = ? LIMIT 1').bind(address.postal_code).first<any>();
    if (!inZone) return jsonError(c, 409, 'Biteway is not delivering to this PIN code yet.');
  }

  const ids = [...quantities.keys()];
  const placeholders = ids.map(() => '?').join(',');
  const menuResult = await c.env.BITEWAY_DB.prepare(
    'SELECT id, restaurant_id, name, price_paise, is_available FROM menu_items WHERE id IN (' + placeholders + ')',
  ).bind(...ids).all<any>();
  const menuItems = menuResult.results || [];
  if (menuItems.length !== ids.length) return jsonError(c, 400, 'One or more menu items are no longer available.');
  if (menuItems.some((item: any) => !item.is_available)) return jsonError(c, 409, 'One or more menu items are currently unavailable.');
  const restaurantIds = new Set(menuItems.map((item: any) => item.restaurant_id));
  if (restaurantIds.size !== 1) return jsonError(c, 400, 'An order can contain items from only one restaurant.');

  const restaurantId = String(menuItems[0].restaurant_id);
  const restaurant = await c.env.BITEWAY_DB.prepare(
    "SELECT id FROM restaurants WHERE id = ? AND status = 'approved'",
  ).bind(restaurantId).first<any>();
  if (!restaurant) return jsonError(c, 409, 'This restaurant is not accepting orders.');

  let subtotal = 0;
  const lines = menuItems.map((item: any) => {
    const unitPrice = Number(item.price_paise);
    const quantity = quantities.get(String(item.id)) || 0;
    const lineTotal = unitPrice * quantity;
    if (!Number.isSafeInteger(unitPrice) || unitPrice < 0 || !Number.isSafeInteger(lineTotal)) throw new Error('Invalid menu price.');
    subtotal += lineTotal;
    return { id: crypto.randomUUID(), menuItemId: String(item.id), name: String(item.name), unitPrice, quantity, lineTotal };
  });
  if (!Number.isSafeInteger(subtotal) || subtotal <= 0) return jsonError(c, 400, 'Order total is invalid.');

  const db = c.env.BITEWAY_DB;
  let discountPaise = 0;
  let appliedOffer: any = null;
  if (offerCode) {
    const checked = await findEligibleOffer(db, offerCode, auth.user.id, restaurantId, subtotal);
    if ('error' in checked && checked.error) return jsonError(c, 409, checked.error);
    discountPaise = checked.discountPaise;
    appliedOffer = checked.offer;
  }
  const totalPaise = subtotal - discountPaise;
  const orderId = crypto.randomUUID();
  const orderNumber = 100000000 + (crypto.getRandomValues(new Uint32Array(1))[0] % 900000000);
  const statements = [
    db.prepare(
      "INSERT INTO orders (id, order_number, customer_id, restaurant_id, delivery_address_id, status, currency, subtotal_paise, delivery_fee_paise, tax_paise, discount_paise, total_paise, payment_status, customer_note) VALUES (?, ?, ?, ?, ?, 'placed', 'INR', ?, 0, 0, ?, ?, 'pending', ?)",
    ).bind(orderId, orderNumber, auth.user.id, restaurantId, addressId, subtotal, discountPaise, totalPaise, customerNote || null),
    ...(appliedOffer ? [db.prepare('INSERT INTO offer_redemptions (id,offer_id,order_id,customer_id,discount_paise) VALUES (?,?,?,?,?)').bind(crypto.randomUUID(), appliedOffer.id, orderId, auth.user.id, discountPaise)] : []),
    ...lines.map((line) => db.prepare(
      'INSERT INTO order_items (id, order_id, menu_item_id, item_name_snapshot, unit_price_paise, quantity, line_total_paise) VALUES (?, ?, ?, ?, ?, ?, ?)',
    ).bind(line.id, orderId, line.menuItemId, line.name, line.unitPrice, line.quantity, line.lineTotal)),
  ];
  try {
    await db.batch(statements);
  } catch (error) {
    console.error('Order creation failed:', error instanceof Error ? error.message : 'unknown');
    return jsonError(c, 409, 'The order could not be placed. Please refresh the menu and try again.');
  }

  return c.json({
    accepted: true,
    order: {
      id: orderId, orderNumber, restaurantId, status: 'placed',
      paymentMethod: 'cash_on_delivery', paymentStatus: 'pending', currency: 'INR',
      subtotalPaise: subtotal, deliveryFeePaise: 0, taxPaise: 0, discountPaise, totalPaise, offerCode: appliedOffer?.code || null,
      items: lines.map((line) => ({
        id: line.id, menuItemId: line.menuItemId, name: line.name,
        unitPricePaise: line.unitPrice, quantity: line.quantity, lineTotalPaise: line.lineTotal,
      })),
    },
  }, 201);
});

app.get('/api/v1/orders', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  const result = await c.env.BITEWAY_DB.prepare(
`SELECT o.id, o.order_number AS orderNumber, o.restaurant_id AS restaurantId, r.name AS restaurantName, o.status, o.payment_status AS paymentStatus, o.currency, o.total_paise AS totalPaise, o.created_at AS createdAt, CASE WHEN dp.location_updated_at >= strftime('%Y-%m-%dT%H:%M:%fZ','now','-3 minutes') THEN dp.latitude ELSE NULL END AS deliveryLatitude, CASE WHEN dp.location_updated_at >= strftime('%Y-%m-%dT%H:%M:%fZ','now','-3 minutes') THEN dp.longitude ELSE NULL END AS deliveryLongitude, dp.location_updated_at AS deliveryLocationUpdatedAt, ca.latitude AS customerLatitude, ca.longitude AS customerLongitude, rl.latitude AS restaurantLatitude, rl.longitude AS restaurantLongitude FROM orders o JOIN restaurants r ON r.id = o.restaurant_id LEFT JOIN order_assignments oa ON oa.order_id=o.id LEFT JOIN delivery_profiles dp ON dp.user_id=oa.delivery_partner_id LEFT JOIN customer_addresses ca ON ca.id=o.delivery_address_id LEFT JOIN restaurant_locations rl ON rl.restaurant_id=o.restaurant_id AND rl.is_active=1 WHERE o.customer_id = ? ORDER BY o.created_at DESC LIMIT 50`,
  ).bind(auth.user.id).all<any>();
  return c.json({ items: result.results || [] });
});

app.get('/api/v1/orders/:id', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  const order = await c.env.BITEWAY_DB.prepare(
    'SELECT o.id, o.order_number AS orderNumber, o.restaurant_id AS restaurantId, r.name AS restaurantName, o.status, o.payment_status AS paymentStatus, o.currency, o.subtotal_paise AS subtotalPaise, o.delivery_fee_paise AS deliveryFeePaise, o.tax_paise AS taxPaise, o.total_paise AS totalPaise, o.customer_note AS customerNote, o.created_at AS createdAt FROM orders o JOIN restaurants r ON r.id = o.restaurant_id WHERE o.id = ? AND o.customer_id = ?',
  ).bind(c.req.param('id'), auth.user.id).first<any>();
  if (!order) return jsonError(c, 404, 'Order not found.');
  const items = await c.env.BITEWAY_DB.prepare(
    'SELECT item_name_snapshot AS name, unit_price_paise AS unitPricePaise, quantity, line_total_paise AS lineTotalPaise FROM order_items WHERE order_id = ?',
  ).bind(order.id).all<any>();
  return c.json({ order: { ...order, items: items.results || [] } });
});

app.post('/api/v1/orders/:id/cancel', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  const result = await c.env.BITEWAY_DB.prepare(
    "UPDATE orders SET status = 'cancelled', updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = ? AND customer_id = ? AND status = 'placed' AND payment_status = 'pending'",
  ).bind(c.req.param('id'), auth.user.id).run();
  if (!result.meta.changes) return jsonError(c, 409, 'This order can no longer be cancelled online. Contact the restaurant for help.');
  await c.env.BITEWAY_DB.prepare(
    'INSERT INTO order_events (id, order_id, actor_user_id, event_type, note) VALUES (?, ?, ?, ?, ?)',
  ).bind(crypto.randomUUID(), c.req.param('id'), auth.user.id, 'customer_cancelled', null).run();
  return c.json({ cancelled: true });
});

function b2Client(env: Bindings) {
  if (!env.B2_ENDPOINT || !env.B2_REGION || !env.B2_BUCKET || !env.B2_KEY_ID || !env.B2_APPLICATION_KEY) {
    throw new Error('Backblaze B2 storage is not configured.');
  }
  return new AwsClient({
    accessKeyId: env.B2_KEY_ID,
    secretAccessKey: env.B2_APPLICATION_KEY,
    service: 's3',
    region: env.B2_REGION,
  });
}

function b2ObjectUrl(env: Bindings, key: string) {
  const endpoint = new URL(env.B2_ENDPOINT);
  const encodedKey = key.split('/').map((part) => encodeURIComponent(part)).join('/');
  return `https://${env.B2_BUCKET}.${endpoint.host}/${encodedKey}`;
}

app.post('/api/v1/storage/images', async (c) => {
  const claims = await requireFirebase(c);
  if (!claims) return jsonError(c, 401, 'Sign in before uploading an image.');
  const contentType = c.req.header('Content-Type') || '';
  const allowed = new Map([['image/jpeg','jpg'],['image/png','png'],['image/webp','webp'],['image/avif','avif']]);
  const extension = allowed.get(contentType.split(';')[0].trim().toLowerCase());
  if (!extension) return jsonError(c, 415, 'Only JPEG, PNG, WebP and AVIF images are allowed.');
  const declaredLength = Number(c.req.header('Content-Length') || '0');
  if (declaredLength > 10 * 1024 * 1024) return jsonError(c, 413, 'Image must be 10 MB or smaller.');
  const body = await c.req.arrayBuffer();
  if (body.byteLength === 0 || body.byteLength > 10 * 1024 * 1024) return jsonError(c, 413, 'Image must be between 1 byte and 10 MB.');
  const uid = String(claims.user_id || claims.sub);
  const key = `images/${uid}/${crypto.randomUUID()}.${extension}`;
  try {
    const response = await b2Client(c.env).fetch(b2ObjectUrl(c.env, key), {
      method: 'PUT',
      headers: {
        'Content-Type': contentType.split(';')[0].trim().toLowerCase(),
        'Cache-Control': 'public, max-age=31536000, immutable',
        'x-amz-meta-owner-uid': uid,
      },
      body,
    });
    if (!response.ok) {
      console.error('Backblaze B2 upload failed:', response.status, await response.text());
      return jsonError(c, 502, 'Image storage upload failed.');
    }
  } catch (error) {
    console.error('Backblaze B2 upload error:', error instanceof Error ? error.message : 'unknown');
    return jsonError(c, 503, 'Image storage is temporarily unavailable.');
  }
  return c.json({ key, url: `/api/v1/storage/images/${key}`, contentType: contentType.split(';')[0].trim().toLowerCase(), size: body.byteLength }, 201);
});

app.get('/api/v1/storage/images/*', async (c) => {
  const auth = await getAppUser(c);
  if ('error' in auth) return auth.error;
  const key = c.req.path.replace('/api/v1/storage/images/', '');
  if (!key || key.split('/').some((part) => part === '..' || part === '.')) return jsonError(c, 400, 'Invalid image key.');
  try {
    const headers = new Headers();
    const range = c.req.header('Range');
    if (range) headers.set('Range', range);
    const response = await b2Client(c.env).fetch(b2ObjectUrl(c.env, key), {
      method: 'GET',
      headers,
    });
    if (response.status === 404) return jsonError(c, 404, 'Image not found.');
    if (!response.ok) {
      console.error('Backblaze B2 download failed:', response.status);
      return jsonError(c, 502, 'Image storage request failed.');
    }
    const responseHeaders = new Headers();
    for (const name of ['content-type', 'content-length', 'content-range', 'accept-ranges', 'etag']) {
      const value = response.headers.get(name);
      if (value) responseHeaders.set(name, value);
    }
    responseHeaders.set('cache-control', 'public, max-age=31536000, immutable');
    return new Response(response.body, { status: response.status, headers: responseHeaders });
  } catch (error) {
    console.error('Backblaze B2 download error:', error instanceof Error ? error.message : 'unknown');
    return jsonError(c, 503, 'Image storage is temporarily unavailable.');
  }
});

app.route('/api/v1/ops', marketplace);

app.notFound((c) => c.json({ error: 'Not found' }, 404));
app.onError((error, c) => {
  console.error('Biteway Worker request failed:', error.message);
  return c.json({ error: 'Internal server error' }, 500);
});

export default app;
