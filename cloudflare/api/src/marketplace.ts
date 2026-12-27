import { Hono } from 'hono';
import { createRemoteJWKSet, jwtVerify, type JWTPayload } from 'jose';

type Env = {
  BITEWAY_DB: D1Database;
  FIREBASE_PROJECT_ID: string;
};
type Claims = JWTPayload & { user_id?: string; email?: string; email_verified?: boolean; name?: string };
type Context = { Bindings: Env; Variables: { actor: { id: string; role: string; email: string } } };
const ops = new Hono<Context>();
const ADMIN_EMAIL = 'chsandeep829@gmail.com';
function requireAdmin(c: any) {
  const a = c.get('actor');
  return a.role === 'admin' && a.email.toLowerCase() === ADMIN_EMAIL;
}
const keys = createRemoteJWKSet(new URL('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com'));

async function actor(c: any) {
  const token = /^Bearer\s+(.+)$/i.exec(c.req.header('Authorization') || '')?.[1];
  if (!token) return null;
  try {
    const { payload } = await jwtVerify(token, keys, {
      issuer: `https://securetoken.google.com/${c.env.FIREBASE_PROJECT_ID}`,
      audience: c.env.FIREBASE_PROJECT_ID,
      algorithms: ['RS256'],
    });
    const claims = payload as Claims;
    if (!claims.sub || !claims.email || claims.email_verified !== true) return null;
    const uid = String(claims.user_id || claims.sub);
    let user = await c.env.BITEWAY_DB.prepare('SELECT id, role, email, status FROM users WHERE firebase_uid = ?').bind(uid).first();
    const verifiedEmail = claims.email.toLowerCase();
    const isAllowlistedAdmin = verifiedEmail === ADMIN_EMAIL;
    if (!user) {
      const id = crypto.randomUUID();
      const role = isAllowlistedAdmin ? 'admin' : 'customer';
      await c.env.BITEWAY_DB.prepare("INSERT INTO users (id,firebase_uid,email,full_name,role,status) VALUES (?,?,?,?,?,'active')")
        .bind(id, uid, verifiedEmail, typeof claims.name === 'string' ? claims.name.slice(0,120) : null, role).run();
      user = { id, role, email: verifiedEmail, status: 'active' };
    } else if (isAllowlistedAdmin && user.role !== 'admin' && user.status === 'active') {
      // Only the exact, verified administrator email can be promoted.
      await c.env.BITEWAY_DB.prepare("UPDATE users SET role='admin',updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id=? AND email=? AND status='active'")
        .bind(user.id, verifiedEmail).run();
      user = { ...user, role: 'admin' };
    }
    if (user.status !== 'active') return null;
    return { id: String(user.id), role: String(user.role), email: String(user.email) };
  } catch { return null; }
}
ops.use('*', async (c, next) => {
  const user = await actor(c);
  if (!user) return c.json({ error: 'Sign in with a verified Biteway account.' }, 401);
  c.set('actor', user);
  await next();
});
function fail(c: any, status: number, error: string) { return c.json({ error }, status); }
function str(v: unknown, n = 160) { return typeof v === 'string' ? v.trim().slice(0,n) : ''; }
function requireRole(c: any, roles: string[]) { return roles.includes(c.get('actor').role); }
async function event(db: D1Database, orderId: string, userId: string, type: string, note = '') {
  await db.prepare('INSERT INTO order_events (id,order_id,actor_user_id,event_type,note) VALUES (?,?,?,?,?)')
    .bind(crypto.randomUUID(), orderId, userId, type, note || null).run();
}

ops.get('/me', (c) => c.json({ user: c.get('actor') }));

// Restaurant onboarding. New applications remain invisible until admin approval.
ops.post('/restaurants/apply', async (c) => {
  const a = c.get('actor');
  let b: any; try { b = await c.req.json(); } catch { return fail(c,400,'Invalid JSON.'); }
  const name = str(b.name,120), phone = str(b.phone,24), email = str(b.email,160).toLowerCase();
  const description = str(b.description,1000), fssai = str(b.fssaiNumber,40);
  const address = str(b.addressLine,300), locality = str(b.locality,120), city = str(b.city,100), state = str(b.state,100), pin = str(b.postalCode,6);
  const latitude = b.latitude == null ? null : Number(b.latitude), longitude = b.longitude == null ? null : Number(b.longitude);
  if ((latitude === null) !== (longitude === null) || (latitude !== null && (!Number.isFinite(latitude) || latitude < -90 || latitude > 90 || !Number.isFinite(longitude) || longitude < -180 || longitude > 180))) return fail(c,400,'Restaurant map coordinates are invalid.');
  const cuisines = Array.isArray(b.cuisineTypes) ? b.cuisineTypes.slice(0,10).map((x:unknown)=>str(x,40)).filter(Boolean) : [];
  if (!name || !phone || !address || !city || !state || !/^\d{6}$/.test(pin) || latitude === null || longitude === null) return fail(c,400,'Name, phone, address, city, state, valid 6-digit PIN and confirmed map location are required.');
  const existing = await c.env.BITEWAY_DB.prepare("SELECT id FROM restaurants WHERE owner_user_id = ? AND status IN ('pending','approved')").bind(a.id).first();
  if (existing) return fail(c,409,'You already have a restaurant application or approved restaurant.');
  const id=crypto.randomUUID(), slug=name.toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'')+'-'+id.slice(0,6);
  await c.env.BITEWAY_DB.batch([
    c.env.BITEWAY_DB.prepare("INSERT INTO restaurants (id,owner_user_id,name,slug,description,phone_e164,email,fssai_number,status,cuisine_types) VALUES (?,?,?,?,?,?,?,?,'pending',?)")
      .bind(id,a.id,name,slug,description,phone,email || a.email,fssai || null,JSON.stringify(cuisines)),
    c.env.BITEWAY_DB.prepare('INSERT INTO restaurant_locations (id,restaurant_id,address_line,locality,city,state,postal_code,latitude,longitude) VALUES (?,?,?,?,?,?,?,?,?)')
      .bind(crypto.randomUUID(),id,address,locality || null,city,state,pin,latitude,longitude),
    c.env.BITEWAY_DB.prepare("UPDATE users SET role='restaurant_owner' WHERE id=? AND role='customer'").bind(a.id),
  ]);
  return c.json({ submitted:true, restaurantId:id, status:'pending' },201);
});
ops.get('/restaurants/mine', async (c) => {
  const a=c.get('actor');
  const r=await c.env.BITEWAY_DB.prepare('SELECT r.id,r.name,r.description,r.status,r.cuisine_types AS cuisineTypes,r.created_at AS createdAt,rl.address_line AS addressLine,rl.locality,rl.city,rl.state,rl.postal_code AS postalCode,rl.latitude,rl.longitude FROM restaurants r LEFT JOIN restaurant_locations rl ON rl.restaurant_id=r.id AND rl.is_active=1 WHERE r.owner_user_id=? ORDER BY r.created_at DESC')
    .bind(a.id).all();
  return c.json({items:r.results||[]});
});
ops.post('/restaurants/:id/menu/categories', async (c) => {
  const a=c.get('actor'); const id=c.req.param('id');
  const owned=await c.env.BITEWAY_DB.prepare("SELECT id FROM restaurants WHERE id=? AND owner_user_id=? AND status='approved'").bind(id,a.id).first();
  if(!owned) return fail(c,403,'Approved restaurant ownership required.');
  let b:any; try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const name=str(b.name,80); if(!name) return fail(c,400,'Category name is required.');
  const categoryId=crypto.randomUUID();
  await c.env.BITEWAY_DB.prepare('INSERT INTO menu_categories (id,restaurant_id,name,sort_order) VALUES (?,?,?,?)').bind(categoryId,id,name,Number.isInteger(b.sortOrder)?b.sortOrder:0).run();
  return c.json({id:categoryId,name},201);
});
ops.post('/restaurants/:id/menu/items', async (c) => {
  const a=c.get('actor'), id=c.req.param('id');
  const owned=await c.env.BITEWAY_DB.prepare("SELECT id FROM restaurants WHERE id=? AND owner_user_id=? AND status='approved'").bind(id,a.id).first();
  if(!owned) return fail(c,403,'Approved restaurant ownership required.');
  let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const name=str(b.name,120), description=str(b.description,500), price=Number(b.pricePaise), categoryId=str(b.categoryId,64);
  if(!name || !Number.isSafeInteger(price) || price<100) return fail(c,400,'Name and price (at least ₹1, in paise) are required.');
  if(categoryId && !await c.env.BITEWAY_DB.prepare('SELECT id FROM menu_categories WHERE id=? AND restaurant_id=?').bind(categoryId,id).first()) return fail(c,400,'Invalid category.');
  const itemId=crypto.randomUUID();
  await c.env.BITEWAY_DB.prepare('INSERT INTO menu_items (id,restaurant_id,category_id,name,description,price_paise,is_vegetarian,is_available,image_url) VALUES (?,?,?,?,?,?,?,?,?)')
    .bind(itemId,id,categoryId||null,name,description,price,b.isVegetarian===true?1:0,b.isAvailable===false?0:1,str(b.imageUrl,500)||null).run();
  return c.json({id:itemId,name,pricePaise:price},201);
});
ops.patch('/restaurants/:id/menu/items/:itemId', async (c) => {
  const a=c.get('actor'), id=c.req.param('id'), itemId=c.req.param('itemId');
  const owned=await c.env.BITEWAY_DB.prepare("SELECT id FROM restaurants WHERE id=? AND owner_user_id=? AND status='approved'").bind(id,a.id).first();
  if(!owned) return fail(c,403,'Approved restaurant ownership required.');
  let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const price=b.pricePaise===undefined?null:Number(b.pricePaise);
  if(price!==null && (!Number.isSafeInteger(price)||price<100)) return fail(c,400,'Invalid price.');
  const r=await c.env.BITEWAY_DB.prepare('UPDATE menu_items SET price_paise=COALESCE(?,price_paise),is_available=COALESCE(?,is_available),updated_at=strftime(\'%Y-%m-%dT%H:%M:%fZ\',\'now\') WHERE id=? AND restaurant_id=?')
    .bind(price,b.isAvailable===undefined?null:(b.isAvailable?1:0),itemId,id).run();
  if(!r.meta.changes) return fail(c,404,'Menu item not found.');
  return c.json({updated:true});
});
ops.get('/restaurants/:id/orders', async (c) => {
  const a=c.get('actor'), id=c.req.param('id');
  const owned=await c.env.BITEWAY_DB.prepare('SELECT id FROM restaurants WHERE id=? AND owner_user_id=?').bind(id,a.id).first();
  if(!owned) return fail(c,403,'Restaurant ownership required.');
  const r=await c.env.BITEWAY_DB.prepare('SELECT o.id,o.order_number AS orderNumber,o.status,o.total_paise AS totalPaise,o.created_at AS createdAt,u.full_name AS customerName FROM orders o JOIN users u ON u.id=o.customer_id WHERE o.restaurant_id=? ORDER BY o.created_at DESC LIMIT 100').bind(id).all();
  return c.json({items:r.results||[]});
});
ops.post('/restaurants/:id/orders/:orderId/status', async (c) => {
  const a=c.get('actor'), id=c.req.param('id'), orderId=c.req.param('orderId');
  const owned=await c.env.BITEWAY_DB.prepare('SELECT id FROM restaurants WHERE id=? AND owner_user_id=?').bind(id,a.id).first();
  if(!owned) return fail(c,403,'Restaurant ownership required.');
  let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const next=str(b.status,32);
  if(!['accepted','preparing','ready_for_pickup','cancelled'].includes(next)) return fail(c,400,'Invalid restaurant order status.');
  const allowed:Record<string,string[]>={accepted:['placed'],preparing:['accepted'],ready_for_pickup:['preparing'],cancelled:['placed','accepted']};
  const current=await c.env.BITEWAY_DB.prepare('SELECT status FROM orders WHERE id=? AND restaurant_id=?').bind(orderId,id).first();
  if(!current || !allowed[next].includes(String(current.status))) return fail(c,409,'Order status transition is not allowed.');
  await c.env.BITEWAY_DB.prepare("UPDATE orders SET status=?,updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id=?").bind(next,orderId).run();
  await event(c.env.BITEWAY_DB,orderId,a.id,next);
  return c.json({updated:true,status:next});
});

// Delivery partner application and job lifecycle.
ops.post('/delivery/apply', async (c) => {
  const a=c.get('actor');let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const name=str(b.fullName,120), phone=str(b.phone,24), vehicle=str(b.vehicleType,20), number=str(b.vehicleNumber,30);
  if(!name || !/^\+?[0-9]{10,15}$/.test(phone.replace(/[\s()-]/g,'')) || !['bike','scooter','bicycle','other'].includes(vehicle)) return fail(c,400,'Name, valid phone and vehicle type are required.');
  await c.env.BITEWAY_DB.prepare("INSERT INTO delivery_profiles (user_id,full_name,phone_e164,vehicle_type,vehicle_number,status) VALUES (?,?,?,?,?,'pending') ON CONFLICT(user_id) DO UPDATE SET full_name=excluded.full_name,phone_e164=excluded.phone_e164,vehicle_type=excluded.vehicle_type,vehicle_number=excluded.vehicle_number,updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now')")
    .bind(a.id,name,phone,vehicle,number||null).run();
  await c.env.BITEWAY_DB.prepare("UPDATE users SET role='delivery_partner' WHERE id=? AND role='customer'").bind(a.id).run();
  return c.json({submitted:true,status:'pending'},201);
});
ops.get('/delivery/me', async (c) => {
  const a=c.get('actor');
  const profile=await c.env.BITEWAY_DB.prepare('SELECT full_name AS fullName,phone_e164 AS phone,vehicle_type AS vehicleType,vehicle_number AS vehicleNumber,status,is_online AS isOnline,latitude,longitude,location_updated_at AS locationUpdatedAt FROM delivery_profiles WHERE user_id=?').bind(a.id).first();
  return c.json({profile:profile?{...profile,isOnline:Boolean(profile.isOnline)}:null});
});
ops.post('/delivery/online', async (c) => {
  const a=c.get('actor');let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const r=await c.env.BITEWAY_DB.prepare("UPDATE delivery_profiles SET is_online=?,latitude=CASE WHEN ?=1 THEN latitude ELSE NULL END,longitude=CASE WHEN ?=1 THEN longitude ELSE NULL END,location_updated_at=CASE WHEN ?=1 THEN location_updated_at ELSE NULL END,updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE user_id=? AND status='approved'").bind(b.online?1:0,b.online?1:0,b.online?1:0,b.online?1:0,a.id).run();
  if(!r.meta.changes) return fail(c,403,'Only approved delivery partners can go online.');
  return c.json({online:Boolean(b.online)});
});
ops.post('/delivery/location', async (c) => {
  const a=c.get('actor');let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const latitude=Number(b.latitude),longitude=Number(b.longitude);
  if(!Number.isFinite(latitude)||latitude < -90||latitude > 90||!Number.isFinite(longitude)||longitude < -180||longitude > 180) return fail(c,400,'Valid GPS coordinates are required.');
  const result=await c.env.BITEWAY_DB.prepare("UPDATE delivery_profiles SET latitude=?,longitude=?,location_updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now'),updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE user_id=? AND status='approved' AND is_online=1").bind(latitude,longitude,a.id).run();
  if(!result.meta.changes) return fail(c,403,'Only approved online delivery partners can share live location.');
  return c.json({updated:true,latitude,longitude});
});
ops.post('/delivery/location', async (c) => {
  const a=c.get('actor');
  let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const latitude=Number(b.latitude), longitude=Number(b.longitude);
  const accuracy=Number.isFinite(Number(b.accuracy))?Math.max(0,Math.min(10000,Number(b.accuracy))):null;
  const heading=Number.isFinite(Number(b.heading))?Number(b.heading):null;
  const speed=Number.isFinite(Number(b.speed))?Math.max(0,Number(b.speed)):null;
  if(!Number.isFinite(latitude)||!Number.isFinite(longitude)||latitude < -90||latitude > 90||longitude < -180||longitude > 180) return fail(c,400,'Valid latitude and longitude are required.');
  const partner=await c.env.BITEWAY_DB.prepare("SELECT user_id FROM delivery_profiles WHERE user_id=? AND status='approved' AND is_online=1").bind(a.id).first();
  if(!partner) return fail(c,403,'Only approved online delivery partners can share live location.');
  await c.env.BITEWAY_DB.prepare("INSERT INTO delivery_locations (delivery_partner_id,latitude,longitude,accuracy_m,heading_deg,speed_mps,updated_at) VALUES (?,?,?,?,?,?,strftime('%Y-%m-%dT%H:%M:%fZ','now')) ON CONFLICT(delivery_partner_id) DO UPDATE SET latitude=excluded.latitude,longitude=excluded.longitude,accuracy_m=excluded.accuracy_m,heading_deg=excluded.heading_deg,speed_mps=excluded.speed_mps,updated_at=strftime('%Y-%m-%dT%H:%M:%fZ','now')")
    .bind(a.id,latitude,longitude,accuracy,heading,speed).run();
  return c.json({updated:true});
});

ops.get('/delivery/jobs', async (c) => {
  const a=c.get('actor');
  const r=await c.env.BITEWAY_DB.prepare('SELECT o.id,o.order_number AS orderNumber,o.status,o.total_paise AS totalPaise,rl.address_line AS pickupAddress,rl.city AS pickupCity,rl.latitude AS pickupLatitude,rl.longitude AS pickupLongitude,ca.address_line AS dropAddress,ca.city AS dropCity,ca.latitude AS dropLatitude,ca.longitude AS dropLongitude FROM order_assignments x JOIN orders o ON o.id=x.order_id JOIN restaurants r ON r.id=o.restaurant_id JOIN restaurant_locations rl ON rl.restaurant_id=r.id AND rl.is_active=1 JOIN customer_addresses ca ON ca.id=o.delivery_address_id WHERE x.delivery_partner_id=? AND x.status NOT IN (\'delivered\',\'cancelled\') ORDER BY x.assigned_at DESC').bind(a.id).all();
  return c.json({items:r.results||[]});
});
ops.post('/delivery/jobs/:orderId/status', async (c) => {
  const a=c.get('actor'), orderId=c.req.param('orderId');let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const next=str(b.status,24);
  const x=await c.env.BITEWAY_DB.prepare('SELECT x.status AS assignmentStatus,o.status AS orderStatus FROM order_assignments x JOIN orders o ON o.id=x.order_id WHERE x.order_id=? AND x.delivery_partner_id=?').bind(orderId,a.id).first();
  if(!x) return fail(c,404,'Assigned delivery not found.');
  const map:Record<string,{from:string,to:string}>={accepted:{from:'assigned',to:'accepted'},picked_up:{from:'accepted',to:'picked_up'},delivered:{from:'picked_up',to:'delivered'}};
  if(!map[next] || x.assignmentStatus!==map[next].from) return fail(c,409,'Delivery status transition is not allowed.');
  const orderStatus=next==='picked_up'?'picked_up':next==='delivered'?'delivered':x.orderStatus;
  await c.env.BITEWAY_DB.batch([
    c.env.BITEWAY_DB.prepare('UPDATE order_assignments SET status=?,updated_at=strftime(\'%Y-%m-%dT%H:%M:%fZ\',\'now\') WHERE order_id=?').bind(map[next].to,orderId),
    c.env.BITEWAY_DB.prepare('UPDATE orders SET status=?,updated_at=strftime(\'%Y-%m-%dT%H:%M:%fZ\',\'now\') WHERE id=?').bind(orderStatus,orderId),
  ]);
  await event(c.env.BITEWAY_DB,orderId,a.id,next);
  return c.json({updated:true,status:orderStatus});
});

// Admin endpoints are role-gated; never expose a public "make me admin" route.
ops.get('/admin/map', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  const db=c.env.BITEWAY_DB;
  const [restaurants,partners,orders]=await Promise.all([
    db.prepare("SELECT r.id,r.name,rl.city,rl.latitude,rl.longitude FROM restaurants r JOIN restaurant_locations rl ON rl.restaurant_id=r.id AND rl.is_active=1 WHERE r.status='approved' AND rl.latitude IS NOT NULL AND rl.longitude IS NOT NULL ORDER BY r.name LIMIT 500").all(),
    db.prepare("SELECT d.user_id AS userId,d.full_name AS fullName,l.latitude,l.longitude,l.accuracy_m AS accuracy,l.updated_at AS updatedAt FROM delivery_profiles d JOIN delivery_locations l ON l.delivery_partner_id=d.user_id WHERE d.status='approved' AND d.is_online=1 AND l.updated_at >= strftime('%Y-%m-%dT%H:%M:%fZ','now','-5 minutes') ORDER BY l.updated_at DESC LIMIT 500").all(),
    db.prepare("SELECT o.id,o.order_number AS orderNumber,o.status,rl.latitude AS pickupLatitude,rl.longitude AS pickupLongitude,ca.latitude AS dropLatitude,ca.longitude AS dropLongitude FROM orders o JOIN order_assignments x ON x.order_id=o.id JOIN restaurant_locations rl ON rl.restaurant_id=o.restaurant_id AND rl.is_active=1 JOIN customer_addresses ca ON ca.id=o.delivery_address_id WHERE o.status IN ('ready_for_pickup','picked_up') AND x.status IN ('assigned','accepted','picked_up') ORDER BY o.created_at DESC LIMIT 300").all(),
  ]);
  return c.json({restaurants:restaurants.results||[],partners:partners.results||[],orders:orders.results||[]});
});

ops.get('/admin/overview', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  const db=c.env.BITEWAY_DB;
  const [users,restaurants,orders,delivery,pendingRestaurants,pendingDelivery]=await Promise.all([
    db.prepare('SELECT COUNT(*) AS count FROM users').first(),
    db.prepare('SELECT COUNT(*) AS count FROM restaurants').first(),
    db.prepare('SELECT COUNT(*) AS count FROM orders').first(),
    db.prepare('SELECT COUNT(*) AS count FROM delivery_profiles').first(),
    db.prepare("SELECT COUNT(*) AS count FROM restaurants WHERE status='pending'").first(),
    db.prepare("SELECT COUNT(*) AS count FROM delivery_profiles WHERE status='pending'").first(),
  ]);
  return c.json({users:users?.count||0,restaurants:restaurants?.count||0,orders:orders?.count||0,deliveryPartners:delivery?.count||0,pendingRestaurants:pendingRestaurants?.count||0,pendingDelivery:pendingDelivery?.count||0});
});
ops.get('/admin/restaurants', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  const r=await c.env.BITEWAY_DB.prepare('SELECT r.id,r.name,r.status,r.phone_e164 AS phone,r.fssai_number AS fssaiNumber,u.email,rl.city,rl.postal_code AS postalCode,rl.latitude,rl.longitude FROM restaurants r JOIN users u ON u.id=r.owner_user_id LEFT JOIN restaurant_locations rl ON rl.restaurant_id=r.id ORDER BY r.created_at DESC LIMIT 200').all();
  return c.json({items:r.results||[]});
});
ops.post('/admin/restaurants/:id/decision', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const status=b.status==='approved'?'approved':b.status==='rejected'?'rejected':null;
  if(!status) return fail(c,400,'Decision must be approved or rejected.');
  const r=await c.env.BITEWAY_DB.prepare('UPDATE restaurants SET status=?,updated_at=strftime(\'%Y-%m-%dT%H:%M:%fZ\',\'now\') WHERE id=? AND status=\'pending\'').bind(status,c.req.param('id')).run();
  if(!r.meta.changes) return fail(c,404,'Pending restaurant not found.');
  return c.json({updated:true,status});
});
ops.get('/admin/delivery', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  const r=await c.env.BITEWAY_DB.prepare('SELECT d.user_id AS userId,d.full_name AS fullName,d.phone_e164 AS phone,d.vehicle_type AS vehicleType,d.vehicle_number AS vehicleNumber,d.status,d.is_online AS isOnline,d.latitude,d.longitude,d.location_updated_at AS locationUpdatedAt,u.email FROM delivery_profiles d JOIN users u ON u.id=d.user_id ORDER BY d.created_at DESC LIMIT 200').all();
  return c.json({items:(r.results||[]).map((x:any)=>({...x,isOnline:Boolean(x.isOnline)}))});
});
ops.post('/admin/delivery/:userId/decision', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const status=b.status==='approved'?'approved':b.status==='rejected'?'rejected':null;
  if(!status) return fail(c,400,'Decision must be approved or rejected.');
  const r=await c.env.BITEWAY_DB.prepare('UPDATE delivery_profiles SET status=?,is_online=0,updated_at=strftime(\'%Y-%m-%dT%H:%M:%fZ\',\'now\') WHERE user_id=? AND status=\'pending\'').bind(status,c.req.param('userId')).run();
  if(!r.meta.changes) return fail(c,404,'Pending delivery application not found.');
  return c.json({updated:true,status});
});
ops.get('/admin/map', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  const db=c.env.BITEWAY_DB;
  const [partners,restaurants,orders]=await Promise.all([
    db.prepare("SELECT d.user_id AS userId,d.full_name AS fullName,d.latitude,d.longitude,d.location_updated_at AS locationUpdatedAt FROM delivery_profiles d WHERE d.status='approved' AND d.is_online=1 AND d.latitude IS NOT NULL AND d.longitude IS NOT NULL AND d.location_updated_at >= strftime('%Y-%m-%dT%H:%M:%fZ','now','-3 minutes')").all(),
    db.prepare("SELECT r.id,r.name,rl.latitude,rl.longitude,rl.city FROM restaurants r JOIN restaurant_locations rl ON rl.restaurant_id=r.id AND rl.is_active=1 WHERE r.status='approved' AND rl.latitude IS NOT NULL AND rl.longitude IS NOT NULL").all(),
    db.prepare("SELECT o.id,o.order_number AS orderNumber,o.status,ca.latitude AS dropLatitude,ca.longitude AS dropLongitude,rl.latitude AS pickupLatitude,rl.longitude AS pickupLongitude FROM orders o JOIN customer_addresses ca ON ca.id=o.delivery_address_id JOIN restaurant_locations rl ON rl.restaurant_id=o.restaurant_id AND rl.is_active=1 WHERE o.status IN ('placed','accepted','preparing','ready_for_pickup','picked_up')").all(),
  ]);
  return c.json({deliveryPartners:partners.results||[],restaurants:restaurants.results||[],activeOrders:orders.results||[]});
});
ops.get('/admin/orders', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  const r=await c.env.BITEWAY_DB.prepare('SELECT o.id,o.order_number AS orderNumber,o.status,o.total_paise AS totalPaise,o.payment_status AS paymentStatus,r.name AS restaurantName,u.email AS customerEmail FROM orders o JOIN restaurants r ON r.id=o.restaurant_id JOIN users u ON u.id=o.customer_id ORDER BY o.created_at DESC LIMIT 200').all();
  return c.json({items:r.results||[]});
});
ops.post('/admin/orders/:orderId/assign', async (c) => {
  const a=c.get('actor');if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const partnerId=str(b.deliveryPartnerId,128);
  const partner=await c.env.BITEWAY_DB.prepare("SELECT user_id FROM delivery_profiles WHERE user_id=? AND status='approved' AND is_online=1").bind(partnerId).first();
  if(!partner) return fail(c,409,'Choose an approved online delivery partner.');
  const orderId=c.req.param('orderId');
  const order=await c.env.BITEWAY_DB.prepare("SELECT id,status FROM orders WHERE id=? AND status='ready_for_pickup'").bind(orderId).first();
  if(!order) return fail(c,409,'Only ready-for-pickup orders can be assigned.');
  try {
    await c.env.BITEWAY_DB.prepare("INSERT INTO order_assignments (id,order_id,delivery_partner_id,assigned_by,status) VALUES (?,?,?,?,'assigned')")
      .bind(crypto.randomUUID(),orderId,partnerId,a.id).run();
  } catch { return fail(c,409,'Order already has a delivery assignment.'); }
  await event(c.env.BITEWAY_DB,orderId,a.id,'delivery_assigned');
  return c.json({assigned:true});
});
ops.get('/orders/:orderId/events', async (c) => {
  const a=c.get('actor'), orderId=c.req.param('orderId');
  const order=await c.env.BITEWAY_DB.prepare('SELECT customer_id,restaurant_id FROM orders WHERE id=?').bind(orderId).first();
  if(!order) return fail(c,404,'Order not found.');
  const ownsRestaurant=await c.env.BITEWAY_DB.prepare('SELECT id FROM restaurants WHERE id=? AND owner_user_id=?').bind(order.restaurant_id,a.id).first();
  const assigned=await c.env.BITEWAY_DB.prepare('SELECT id FROM order_assignments WHERE order_id=? AND delivery_partner_id=?').bind(orderId,a.id).first();
  if(order.customer_id!==a.id && !ownsRestaurant && !assigned && !(a.role==='admin' && a.email.toLowerCase()===ADMIN_EMAIL)) return fail(c,403,'Order access denied.');
  const r=await c.env.BITEWAY_DB.prepare('SELECT event_type AS type,note,created_at AS createdAt FROM order_events WHERE order_id=? ORDER BY created_at').bind(orderId).all();
  return c.json({items:r.results||[]});
});

ops.get('/admin/zones', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  const r=await c.env.BITEWAY_DB.prepare('SELECT id,city,state,postal_code AS postalCode,is_active AS isActive FROM service_zones ORDER BY state,city,postal_code').all();
  return c.json({items:(r.results||[]).map((x:any)=>({...x,isActive:Boolean(x.isActive)}))});
});
ops.post('/admin/zones', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  let b:any;try{b=await c.req.json();}catch{return fail(c,400,'Invalid JSON.');}
  const city=str(b.city,100),state=str(b.state,100),pin=str(b.postalCode,6);
  if(!city||!state||!/^\d{6}$/.test(pin)) return fail(c,400,'City, state and 6-digit PIN are required.');
  const id=crypto.randomUUID();
  try{await c.env.BITEWAY_DB.prepare('INSERT INTO service_zones (id,city,state,postal_code,is_active) VALUES (?,?,?,?,1)').bind(id,city,state,pin).run();}
  catch{return fail(c,409,'This city and PIN code are already configured.');}
  return c.json({id,city,state,postalCode:pin,isActive:true},201);
});
ops.delete('/admin/zones/:id', async (c) => {
  if(!requireAdmin(c)) return fail(c,403,'Admin access required.');
  const r=await c.env.BITEWAY_DB.prepare('DELETE FROM service_zones WHERE id=?').bind(c.req.param('id')).run();
  if(!r.meta.changes) return fail(c,404,'Service zone not found.');
  return c.json({deleted:true});
});

export default ops;
