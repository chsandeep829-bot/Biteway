import { Hono } from 'hono';
import { cors } from 'hono/cors';
import { createRemoteJWKSet, jwtVerify, type JWTPayload } from 'jose';

type Bindings = {
  BITEWAY_DB: D1Database;
  BITEWAY_MEDIA: R2Bucket;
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
    allowMethods: ['GET', 'POST', 'OPTIONS'],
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
  const response = await fetch(`${base}/v1/email`, {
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

app.get('/api/v1/health', (c) => c.json({ status: 'ok', service: 'biteway-api', storage: 'cloudflare-d1-r2', timestamp: new Date().toISOString() }));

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
  const city = c.req.query('city')?.trim();
  const postalCode = c.req.query('postalCode')?.trim();
  const search = c.req.query('q')?.trim();
  const requestedLimit = Number.parseInt(c.req.query('limit') || '20', 10);
  const limit = Math.min(Math.max(Number.isFinite(requestedLimit) ? requestedLimit : 20, 1), 50);

  const where = ["r.status = 'approved'", 'rl.is_active = 1'];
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
            rl.city, rl.state, rl.postal_code AS postalCode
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

  return c.json({
    restaurant,
    categories: (result.results || []).map((row: any) => ({ ...row, items: JSON.parse(row.items || '[]') })),
  });
});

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
  await c.env.BITEWAY_MEDIA.put(key, body, {
    httpMetadata: { contentType, cacheControl: 'public, max-age=31536000, immutable' },
    customMetadata: { ownerUid: uid },
  });
  return c.json({ key, url: `/api/v1/storage/images/${key}`, contentType, size: body.byteLength }, 201);
});

app.get('/api/v1/storage/images/*', async (c) => {
  const key = c.req.path.replace('/api/v1/storage/images/', '');
  if (!key || key.includes('..') || key.startsWith('/')) return jsonError(c, 400, 'Invalid image key.');
  const object = await c.env.BITEWAY_MEDIA.get(key);
  if (!object) return jsonError(c, 404, 'Image not found.');
  const headers = new Headers();
  object.writeHttpMetadata(headers);
  headers.set('etag', object.httpEtag);
  headers.set('cache-control', 'public, max-age=31536000, immutable');
  return new Response(object.body, { headers });
});

app.notFound((c) => c.json({ error: 'Not found' }, 404));
app.onError((error, c) => {
  console.error('Biteway Worker request failed:', error.message);
  return c.json({ error: 'Internal server error' }, 500);
});

export default app;
