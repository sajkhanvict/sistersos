import crypto from 'node:crypto';

// ---------------------------------------------------------------------------
// Errors, small utilities and constants
// ---------------------------------------------------------------------------

export class ApiError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

export function fail(message, status = 400) {
  throw new ApiError(status, message);
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const isUuid = (value) => typeof value === 'string' && UUID_RE.test(value);
const newId = () => crypto.randomUUID();
const iso = (d) => (d ? new Date(d).toISOString() : null);
const now = () => new Date();
const nowIso = () => now().toISOString();

export const DEFAULT_SETTINGS = {
  shareLocationWithCircles: true,
  shareCheckIns: true,
  discoverableProfile: false,
  silentSosByDefault: false,
  soundEnabled: true,
  vibrationEnabled: true,
  messagePreviews: true,
  notifyGuardianResponses: true,
  notifyJourneyReminders: true,
  notifyMissedCheckIns: true,
  notifyCircleUpdates: true,
};

const AVATAR_PALETTE = [
  0xffff6b7d, 0xffb79cff, 0xff6db9ff, 0xff4fd1a5, 0xffffb454, 0xffff8fb1, 0xff7bd8e8, 0xfff59e6c,
];
const ROLE_LABELS = { sister: 'Sister', guardian: 'Guardian', both: 'Both' };
const RESPONDER_LABELS = {
  onMyWay: 'On my way',
  arrived: 'Arrived',
  checkingIn: 'Checking in',
  unable: 'Unable to respond',
};
const RESPONDER_SHORT = {
  onMyWay: 'On my way',
  arrived: 'Arrived',
  checkingIn: 'Checking in',
  unable: 'Unavailable',
};
const CODE_CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const SESSION_DAYS = 30;

function txt(value, max = 500) {
  return typeof value === 'string' ? value.trim().slice(0, max) : '';
}

function canProtect(role) {
  return role === 'sister' || role === 'both';
}

function canRespond(role) {
  return role === 'guardian' || role === 'both';
}

export function firstNameOf(name) {
  const trimmed = String(name ?? '').trim();
  if (!trimmed) return 'there';
  return trimmed.split(/\s+/)[0];
}

export function inviteCodeFromName(name) {
  const letters = String(name).toUpperCase().replace(/[^A-Z0-9]/g, '');
  if (!letters) return 'CIRCLE';
  return letters.length <= 5 ? letters : letters.slice(0, 5);
}

/** Accepts raw codes and invite links such as sistersos://join?code=WORK-8T3K. */
export function normalizeInviteCode(raw) {
  let value = String(raw ?? '').trim();
  if (!value) return '';
  const match = value.match(/code=([A-Za-z0-9-]+)/i);
  if (match) value = match[1];
  value = value.trim().toUpperCase();
  if (!value || /\s/.test(value)) return '';
  return value;
}

// ---------------------------------------------------------------------------
// Security helpers
// ---------------------------------------------------------------------------

export function hashPassword(password) {
  const salt = crypto.randomBytes(16);
  const hash = crypto.scryptSync(password, salt, 64);
  return `scrypt$${salt.toString('hex')}$${hash.toString('hex')}`;
}

export function verifyPassword(password, stored) {
  try {
    const [scheme, saltHex, hashHex] = String(stored).split('$');
    if (scheme !== 'scrypt' || !saltHex || !hashHex) return false;
    const expected = Buffer.from(hashHex, 'hex');
    const actual = crypto.scryptSync(password, Buffer.from(saltHex, 'hex'), expected.length);
    return actual.length === expected.length && crypto.timingSafeEqual(actual, expected);
  } catch {
    return false;
  }
}

export function newSessionToken() {
  return crypto.randomBytes(32).toString('hex');
}

export function hashToken(token) {
  return crypto.createHash('sha256').update(String(token)).digest('hex');
}

/**
 * Contact matching key: both the app and the server hash the last 9 digits of
 * a number with this fixed prefix. Accounts store the raw number in users.phone
 * (visible to Circle members so they can call) and this key in users.phone_key.
 */
export function phoneKey(phone) {
  const digits = String(phone ?? '').replace(/\D/g, '');
  if (digits.length < 7) return null;
  return crypto.createHash('sha256').update(`sistersos:phone:${digits.slice(-9)}`).digest('hex');
}

async function withTx(pool, fn) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await fn(client);
    await client.query('COMMIT');
    return result;
  } catch (error) {
    try {
      await client.query('ROLLBACK');
    } catch {
      // Ignore rollback errors.
    }
    throw error;
  } finally {
    client.release();
  }
}

// ---------------------------------------------------------------------------
// Geo helpers (mirror lib/core/utils.dart)
// ---------------------------------------------------------------------------

function radians(deg) {
  return (deg * Math.PI) / 180;
}

function distanceKm(a, b) {
  const dLat = radians(b.lat - a.lat);
  const dLng = radians(b.lng - a.lng);
  const h =
    Math.sin(dLat / 2) ** 2 + Math.cos(radians(a.lat)) * Math.cos(radians(b.lat)) * Math.sin(dLng / 2) ** 2;
  return 2 * 6371 * Math.asin(Math.min(1, Math.sqrt(h)));
}

function etaMinutes(km, speedKmh = 20) {
  if (km <= 0.02) return 0;
  return Math.max(1, Math.ceil((km / speedKmh) * 60));
}

function etaForPoint(from, to, status) {
  if (status === 'arrived' || status === 'unable') return 0;
  const mins = etaMinutes(distanceKm(from, to));
  return status === 'checkingIn' ? Math.max(1, Math.ceil(mins / 2)) : mins;
}

function lerpGeo(a, b, t) {
  const c = Math.min(1, Math.max(0, t));
  return { lat: a.lat + (b.lat - a.lat) * c, lng: a.lng + (b.lng - a.lng) * c };
}

function pointAlong(points, t) {
  if (!Array.isArray(points) || points.length === 0) return { lat: 51.5136, lng: -0.1365 };
  if (points.length === 1) return points[0];
  const c = Math.min(1, Math.max(0, t));
  const scaled = c * (points.length - 1);
  const index = Math.min(Math.max(Math.floor(scaled), 0), points.length - 2);
  return lerpGeo(points[index], points[index + 1], scaled - index);
}

function cleanRoute(route) {
  if (!Array.isArray(route)) return [];
  return route
    .filter((p) => p && Number.isFinite(Number(p.lat)) && Number.isFinite(Number(p.lng)))
    .slice(0, 400)
    .map((p) => ({ lat: Number(p.lat), lng: Number(p.lng) }));
}

function journeyProgress(journey, at) {
  if (journey.status === 'arrived') return 1;
  const total = new Date(journey.expected_arrival_at).getTime() - new Date(journey.started_at).getTime();
  if (total <= 0) return 0.05;
  const end = journey.ended_at ? new Date(journey.ended_at).getTime() : at.getTime();
  const fraction = (end - new Date(journey.started_at).getTime()) / total;
  const limit = journey.status === 'overdue' ? 0.92 : 0.96;
  return Math.min(Math.max(fraction, 0), limit);
}

function journeyPointAt(journey, at) {
  if (journey.status === 'arrived') {
    return { lat: Number(journey.dest_lat), lng: Number(journey.dest_lng) };
  }
  return pointAlong(journey.route ?? [], journeyProgress(journey, at));
}

/** Validates a phone location from the app. Returns null for missing or impossible values. */
function cleanPoint(value) {
  if (!value || typeof value !== 'object') return null;
  const lat = Number(value.lat);
  const lng = Number(value.lng);
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return null;
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
  if (Math.abs(lat) < 0.0001 && Math.abs(lng) < 0.0001) return null;
  return { lat, lng };
}

function cleanAccuracy(value, fallback = 20) {
  const n = Number(value);
  if (!Number.isFinite(n) || n <= 0) return fallback;
  return Math.min(5000, Math.round(n * 10) / 10);
}

function coordLabel(point) {
  return `${point.lat.toFixed(5)}, ${point.lng.toFixed(5)}`;
}

/** Returns the stored location, and saves the app's fresh GPS fix first when it is sent. */
async function saveLocationIfGiven(db, me, input) {
  const stored = {
    lat: Number(me.lat),
    lng: Number(me.lng),
    label: me.location_label,
    accuracyM: Number(me.accuracy_m) || 20,
  };
  const point = cleanPoint(input && input.point);
  if (!point) return stored;
  const label = txt(input.label, 120) || coordLabel(point);
  const accuracyM = cleanAccuracy(input.accuracyM, stored.accuracyM);
  await db.query(
    `UPDATE users SET lat=$1, lng=$2, location_label=$3, accuracy_m=$4, location_updated_at=now(), last_seen_at=now() WHERE id=$5`,
    [point.lat, point.lng, label, accuracyM, me.id],
  );
  return { lat: point.lat, lng: point.lng, label, accuracyM };
}

// ---------------------------------------------------------------------------
// Serialization
// ---------------------------------------------------------------------------

function mergeSettings(raw) {
  const source = raw && typeof raw === 'object' ? raw : {};
  const out = { ...DEFAULT_SETTINGS };
  for (const key of Object.keys(DEFAULT_SETTINGS)) {
    if (typeof source[key] === 'boolean') out[key] = source[key];
  }
  return out;
}

function sanitizeSettings(body) {
  const out = {};
  for (const key of Object.keys(DEFAULT_SETTINGS)) {
    if (typeof body[key] === 'boolean') out[key] = body[key];
  }
  return out;
}

function profileJson(user) {
  return {
    id: user.id,
    name: user.name,
    phone: user.phone,
    email: user.email,
    role: user.role,
    mode: user.mode,
    plan: user.plan,
    isDemo: false,
    onWatch: !!user.on_watch,
    colorValue: Number(user.color_value),
    joinedAt: iso(user.joined_at),
    point: { lat: Number(user.lat), lng: Number(user.lng) },
    locationLabel: user.location_label,
    accuracyM: Number(user.accuracy_m),
    locationUpdatedAt: iso(user.location_updated_at),
  };
}

function memberJson(row, meId, circle, nowMs) {
  const settings = mergeSettings(row.settings);
  const isSelf = row.id === meId;
  const sharing = settings.shareLocationWithCircles;
  const showLocation = isSelf || sharing;
  const recent = nowMs - new Date(row.last_seen_at).getTime() < 5 * 60 * 1000;
  return {
    id: row.id,
    name: row.name,
    phone: row.phone,
    relationship: isSelf
      ? 'You'
      : row.member_relationship || (circle.created_by === row.id ? 'Circle creator' : 'Member'),
    role: row.member_role,
    isAdmin: !!row.member_is_admin,
    colorValue: Number(row.color_value),
    point: showLocation ? { lat: Number(row.lat), lng: Number(row.lng) } : { lat: 0, lng: 0 },
    locationLabel: showLocation ? row.location_label : 'Location private',
    accuracyM: showLocation ? Number(row.accuracy_m) : 0,
    battery: 80,
    isOnline: isSelf ? true : recent && !!row.on_watch,
    isSharingLocation: sharing,
    isSample: false,
    lastSeenAt: iso(row.last_seen_at),
  };
}

function alertJson(row) {
  return {
    id: row.id,
    circleId: row.circle_id,
    triggeredById: row.triggered_by,
    triggeredByName: row.triggered_by_name,
    startedAt: iso(row.started_at),
    endedAt: iso(row.ended_at),
    status: row.status,
    silent: !!row.silent,
    kind: row.kind,
    message: row.message,
    point: { lat: Number(row.lat), lng: Number(row.lng) },
    label: row.label,
    accuracyM: Number(row.accuracy_m),
    responders: Array.isArray(row.responders) ? row.responders : [],
    messages: Array.isArray(row.messages) ? row.messages : [],
    journeyId: row.journey_id ?? null,
    livePoint:
      row.status === 'active' && row.live_lat != null && row.live_lng != null
        ? { lat: Number(row.live_lat), lng: Number(row.live_lng) }
        : null,
    liveLabel: row.status === 'active' ? row.live_label ?? null : null,
    simStep: 0,
    nextSimAtMs: 0,
  };
}

function journeyJson(row) {
  const active = row.status === 'active' || row.status === 'overdue';
  const live =
    active && row.share_route !== false && row.traveler_lat != null && row.traveler_lng != null
      ? { lat: Number(row.traveler_lat), lng: Number(row.traveler_lng) }
      : null;
  return {
    id: row.id,
    travelerId: row.traveler_id,
    travelerName: row.traveler_name,
    title: row.title,
    destinationName: row.destination_name,
    destinationPresetId: row.destination_preset_id,
    destination: { lat: Number(row.dest_lat), lng: Number(row.dest_lng) },
    circleId: row.circle_id,
    startedAt: iso(row.started_at),
    expectedArrivalAt: iso(row.expected_arrival_at),
    checkInIntervalMinutes: Number(row.check_in_interval_minutes),
    nextCheckInAt: iso(row.next_check_in_at),
    lastCheckInAt: iso(row.last_check_in_at),
    status: row.status,
    autoSosOnMiss: !!row.auto_sos_on_miss,
    shareRoute: !!row.share_route,
    route: Array.isArray(row.route) ? row.route : [],
    events: Array.isArray(row.events) ? row.events : [],
    missedCount: Number(row.missed_count),
    sosAlertId: row.sos_alert_id ?? null,
    endedAt: iso(row.ended_at),
    livePoint: live,
    liveLabel: live ? row.traveler_label ?? null : null,
  };
}

function favouriteJson(row) {
  return {
    id: row.id,
    name: row.name,
    address: row.address,
    point: { lat: Number(row.lat), lng: Number(row.lng) },
    createdAt: iso(row.created_at),
  };
}

function notificationJson(row) {
  return {
    id: row.id,
    type: row.type,
    title: row.title,
    body: row.body,
    at: iso(row.at),
    read: !!row.read,
    severity: row.severity,
    alertId: row.alert_id ?? null,
    journeyId: row.journey_id ?? null,
    circleId: row.circle_id ?? null,
  };
}

function systemMessage(text, at = nowIso()) {
  return {
    id: newId(),
    senderId: 'system',
    senderName: 'SisterSOS',
    text,
    sentAt: at,
    isSystem: true,
    isQuickReply: false,
    isLocation: false,
    point: null,
    locationLabel: null,
  };
}

function userMessage(user, text, at = nowIso(), extra = {}) {
  return {
    id: newId(),
    senderId: user.id,
    senderName: user.name,
    text,
    sentAt: at,
    isSystem: false,
    isQuickReply: !!extra.quickReply,
    isLocation: !!extra.location,
    point: extra.point ?? null,
    locationLabel: extra.locationLabel ?? null,
  };
}

// ---------------------------------------------------------------------------
// DB helpers
// ---------------------------------------------------------------------------

async function addNotification(db, userId, n) {
  const id = newId();
  await db.query(
    `INSERT INTO notifications (id, user_id, type, title, body, at, read, severity, alert_id, journey_id, circle_id)
     VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)`,
    [
      id,
      userId,
      n.type,
      txt(n.title, 200),
      txt(n.body, 1000),
      nowIso(),
      !!n.read,
      n.severity || 'info',
      n.alertId || null,
      n.journeyId || null,
      n.circleId || null,
    ],
  );
  return id;
}

async function mustUser(db, userId) {
  if (!isUuid(userId)) fail('Account not found.', 404);
  const { rows } = await db.query('SELECT * FROM users WHERE id = $1', [userId]);
  if (!rows.length) fail('Account not found.', 404);
  return rows[0];
}

async function mustCircle(db, circleId) {
  if (!isUuid(circleId)) fail('Circle not found.', 404);
  const { rows } = await db.query('SELECT * FROM circles WHERE id = $1', [circleId]);
  if (!rows.length) fail('Circle not found.', 404);
  return rows[0];
}

async function membership(db, circleId, userId) {
  const { rows } = await db.query('SELECT * FROM circle_members WHERE circle_id = $1 AND user_id = $2', [
    circleId,
    userId,
  ]);
  return rows[0] || null;
}

async function circleMemberRows(db, circleId) {
  const { rows } = await db.query(
    `SELECT m.user_id, m.role, m.is_admin, u.name, u.plan, u.on_watch, u.settings
       FROM circle_members m JOIN users u ON u.id = m.user_id
      WHERE m.circle_id = $1 ORDER BY m.joined_at ASC`,
    [circleId],
  );
  return rows;
}

async function coMemberIds(db, userId) {
  const { rows } = await db.query(
    `SELECT DISTINCT user_id FROM circle_members
      WHERE user_id <> $1 AND circle_id IN (SELECT circle_id FROM circle_members WHERE user_id = $1)`,
    [userId],
  );
  return rows.map((r) => r.user_id);
}

async function uniqueInviteCode(db, name) {
  const prefix = inviteCodeFromName(name);
  for (let attempt = 0; attempt < 25; attempt++) {
    let suffix = '';
    for (let i = 0; i < 4; i++) suffix += CODE_CHARS[crypto.randomInt(CODE_CHARS.length)];
    const code = `${prefix}-${suffix}`;
    const { rows } = await db.query('SELECT 1 FROM circles WHERE upper(invite_code) = $1', [code]);
    if (!rows.length) return code;
  }
  const tail = Date.now().toString(36).toUpperCase().slice(-4).padStart(4, '0');
  return `${prefix}-${tail}${crypto.randomInt(10)}`;
}

// ---------------------------------------------------------------------------
// Auth
// ---------------------------------------------------------------------------

async function createSession(db, userId) {
  const token = newSessionToken();
  await db.query(
    `INSERT INTO sessions (token_hash, user_id, expires_at) VALUES ($1, $2, now() + ($3 || ' days')::interval)`,
    [hashToken(token), userId, String(SESSION_DAYS)],
  );
  await db.query('DELETE FROM sessions WHERE expires_at <= now()');
  return token;
}

export async function getSessionUser(pool, tokenHash) {
  const { rows } = await pool.query(
    `SELECT u.* FROM sessions s JOIN users u ON u.id = s.user_id
      WHERE s.token_hash = $1 AND s.expires_at > now()`,
    [tokenHash],
  );
  if (!rows.length) return null;
  await pool.query('UPDATE users SET last_seen_at = now() WHERE id = $1', [rows[0].id]);
  return rows[0];
}

export async function signUp(pool, input) {
  const name = txt(input.name, 60);
  const email = txt(input.email, 200).toLowerCase();
  const password = typeof input.password === 'string' ? input.password : '';
  const role = Object.prototype.hasOwnProperty.call(ROLE_LABELS, input.role) ? input.role : 'both';
  const phone = txt(input.phone, 40);
  const mode = role === 'guardian' ? 'respond' : 'protect';
  const rawJoin = txt(input.joinCode ?? '', 200);
  const joinCode = normalizeInviteCode(rawJoin);
  const wantsJoin = rawJoin.length > 0;
  const circleName = txt(input.circleName ?? '', 60) || 'My Safety Circle';

  if (name.length < 2) fail('Tell us your name so Guardians know who needs help.');
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) fail('Enter a valid email address.');
  if (password.length < 8) fail('Use at least 8 characters for your password.');
  if (wantsJoin && !joinCode) fail("Enter a valid invite code, like RIVERSIDE-4M8T.");
  if (!wantsJoin && circleName.length < 2) fail('Give your Circle a name.');

  return withTx(pool, async (db) => {
    const existing = await db.query('SELECT id FROM users WHERE lower(email) = $1', [email]);
    if (existing.rows.length) fail('An account with this email already exists. Sign in instead.', 409);

    let joinCircle = null;
    if (wantsJoin) {
      const found = await db.query('SELECT * FROM circles WHERE upper(invite_code) = $1', [joinCode]);
      if (!found.rows.length) fail("That code doesn't match an active Circle. Check it and try again.");
      joinCircle = found.rows[0];
    }

    const color = AVATAR_PALETTE[crypto.randomInt(AVATAR_PALETTE.length)];
    const userRes = await db.query(
      `INSERT INTO users (email, password_hash, name, phone, phone_key, role, mode, color_value)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8) RETURNING *`,
      [email, hashPassword(password), name, phone, phoneKey(phone), role, mode, color],
    );
    const user = userRes.rows[0];
    const notify = new Set();

    if (joinCircle) {
      await db.query('INSERT INTO circle_members (circle_id, user_id, role) VALUES ($1,$2,$3)', [
        joinCircle.id,
        user.id,
        role,
      ]);
      const admins = await db.query(
        'SELECT user_id FROM circle_members WHERE circle_id = $1 AND is_admin = true AND user_id <> $2',
        [joinCircle.id, user.id],
      );
      for (const admin of admins.rows) {
        await addNotification(db, admin.user_id, {
          type: 'circle',
          title: `${name} joined ${joinCircle.name}`,
          body: `${ROLE_LABELS[role]} · joined with your invite code. Say hello and share how you want alerts routed.`,
          circleId: joinCircle.id,
        });
        notify.add(admin.user_id);
      }
      await addNotification(db, user.id, {
        type: 'circle',
        title: `You joined ${joinCircle.name}`,
        body: "You're a member now. An admin can promote you to help manage the Circle.",
        circleId: joinCircle.id,
      });
      await addNotification(db, user.id, {
        type: 'system',
        title: `Welcome to SisterSOS, ${firstNameOf(name)}`,
        body: 'Your account is live. Open your Circle to see who is watching over you.',
      });
    } else {
      const code = await uniqueInviteCode(db, circleName);
      const circleRes = await db.query(
        `INSERT INTO circles (name, description, icon_key, color_value, invite_code, routing, created_by)
         VALUES ($1,$2,'shield',$3,$4,'allGuardians',$5) RETURNING *`,
        [circleName, 'A private circle for people I trust.', 0xffff6b7d, code, user.id],
      );
      const circle = circleRes.rows[0];
      await db.query(
        `INSERT INTO circle_members (circle_id, user_id, role, is_admin, relationship) VALUES ($1,$2,$3,true,$4)`,
        [circle.id, user.id, role, 'You'],
      );
      await addNotification(db, user.id, {
        type: 'circle',
        title: `${circle.name} created`,
        body: 'Share your invite code, or find contacts to add family and friends faster.',
        circleId: circle.id,
      });
      await addNotification(db, user.id, {
        type: 'system',
        title: `Welcome to SisterSOS, ${firstNameOf(name)}`,
        body: 'Your account is live. Open your Circle to invite Guardians or find contacts.',
      });
    }

    const token = await createSession(db, user.id);
    return { token, userId: user.id, notify: [...notify], message: 'Account created.' };
  });
}

export async function signIn(pool, input) {
  const email = txt(input.email, 200).toLowerCase();
  const password = typeof input.password === 'string' ? input.password : '';
  if (!email || !password) fail('Enter your email and password.');
  const { rows } = await pool.query('SELECT * FROM users WHERE lower(email) = $1', [email]);
  if (!rows.length || !verifyPassword(password, rows[0].password_hash)) {
    fail('Email or password is not correct.', 401);
  }
  const token = await createSession(pool, rows[0].id);
  await pool.query('UPDATE users SET last_seen_at = now() WHERE id = $1', [rows[0].id]);
  return { token, userId: rows[0].id, message: 'Signed in.' };
}

export async function signOut(pool, tokenHash) {
  await pool.query('DELETE FROM sessions WHERE token_hash = $1', [tokenHash]);
  return { message: 'Signed out.' };
}

// ---------------------------------------------------------------------------
// Sync snapshot
// ---------------------------------------------------------------------------

export async function getSyncSnapshot(pool, userId) {
  const me = await mustUser(pool, userId);
  const nowMs = Date.now();
  const settings = mergeSettings(me.settings);
  const circleRows = (
    await pool.query(
      `SELECT c.* FROM circles c JOIN circle_members m ON m.circle_id = c.id
        WHERE m.user_id = $1 ORDER BY c.created_at ASC, c.id ASC`,
      [userId],
    )
  ).rows;
  const circleIds = circleRows.map((c) => c.id);

  let circles = [];
  let alerts = [];
  let journeys = [];

  if (circleIds.length) {
    const memberRows = (
      await pool.query(
        `SELECT m.circle_id, m.role AS member_role, m.is_admin AS member_is_admin,
                m.relationship AS member_relationship, m.joined_at AS member_joined_at,
                u.id, u.name, u.phone, u.on_watch, u.color_value, u.lat, u.lng,
                u.location_label, u.accuracy_m, u.last_seen_at, u.settings
           FROM circle_members m JOIN users u ON u.id = m.user_id
          WHERE m.circle_id = ANY($1::uuid[])
          ORDER BY m.joined_at ASC, u.name ASC`,
        [circleIds],
      )
    ).rows;
    const byCircle = new Map();
    for (const row of memberRows) {
      if (!byCircle.has(row.circle_id)) byCircle.set(row.circle_id, []);
      byCircle.get(row.circle_id).push(row);
    }
    circles = circleRows.map((c) => ({
      id: c.id,
      name: c.name,
      description: c.description,
      iconKey: c.icon_key,
      colorValue: Number(c.color_value),
      inviteCode: c.invite_code,
      routing: c.routing,
      createdAt: iso(c.created_at),
      members: (byCircle.get(c.id) || []).map((row) => memberJson(row, userId, c, nowMs)),
    }));

    const alertRows = (
      await pool.query(
        `SELECT a.*, u.lat AS live_lat, u.lng AS live_lng, u.location_label AS live_label
           FROM alerts a JOIN users u ON u.id = a.triggered_by
          WHERE a.circle_id = ANY($1::uuid[])
          ORDER BY (a.status = 'active') DESC, a.started_at DESC LIMIT 100`,
        [circleIds],
      )
    ).rows;
    alerts = alertRows.map(alertJson);

    const journeyRows = (
      await pool.query(
        `SELECT j.*, u.lat AS traveler_lat, u.lng AS traveler_lng, u.location_label AS traveler_label
           FROM journeys j JOIN users u ON u.id = j.traveler_id
          WHERE j.circle_id = ANY($1::uuid[]) ORDER BY j.started_at DESC LIMIT 100`,
        [circleIds],
      )
    ).rows;
    journeys = journeyRows.map(journeyJson);
  }

  const favouriteRows = (
    await pool.query(
      'SELECT * FROM favourite_places WHERE user_id = $1 ORDER BY created_at ASC, id ASC',
      [userId],
    )
  ).rows;

  const notificationRows = (
    await pool.query('SELECT * FROM notifications WHERE user_id = $1 ORDER BY at DESC LIMIT 100', [userId])
  ).rows;

  const inviteRows = (
    await pool.query(
      `SELECT i.*, c.name AS circle_name, fu.name AS from_name, tu.name AS to_name
         FROM circle_invites i
         JOIN circles c ON c.id = i.circle_id
         JOIN users fu ON fu.id = i.from_user_id
         JOIN users tu ON tu.id = i.to_user_id
        WHERE i.status = 'pending' AND (i.to_user_id = $1 OR i.from_user_id = $1)
        ORDER BY i.created_at DESC`,
      [userId],
    )
  ).rows;

  return {
    profile: profileJson(me),
    circles,
    alerts,
    journeys,
    favourites: favouriteRows.map(favouriteJson),
    notifications: notificationRows.map(notificationJson),
    joinRequests: [],
    invites: inviteRows.map((i) => ({
      id: i.id,
      circleId: i.circle_id,
      circleName: i.circle_name,
      fromUserId: i.from_user_id,
      fromName: i.from_name,
      toUserId: i.to_user_id,
      toName: i.to_name,
      status: i.status,
      createdAt: iso(i.created_at),
      incoming: i.to_user_id === userId,
    })),
    settings,
    serverTime: iso(nowMs),
  };
}

// ---------------------------------------------------------------------------
// Profile, settings, plan
// ---------------------------------------------------------------------------

export async function updateProfile(pool, meId, input) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    const name = input.name !== undefined ? txt(input.name, 60) : me.name;
    if (name.length < 2) fail('Enter your name.');
    const phone = input.phone !== undefined ? txt(input.phone, 40) : me.phone;
    const role = input.role !== undefined ? input.role : me.role;
    if (!Object.prototype.hasOwnProperty.call(ROLE_LABELS, role)) fail('Choose a valid role.');
    let mode = me.mode;
    if (role === 'sister') mode = 'protect';
    if (role === 'guardian') mode = 'respond';
    await db.query('UPDATE users SET name=$1, phone=$2, phone_key=$3, role=$4, mode=$5 WHERE id=$6', [
      name,
      phone,
      phoneKey(phone),
      role,
      mode,
      meId,
    ]);
    await db.query('UPDATE circle_members SET role=$1 WHERE user_id=$2', [role, meId]);
    await db.query("UPDATE journeys SET traveler_name=$1 WHERE traveler_id=$2 AND status IN ('active','overdue')", [
      name,
      meId,
    ]);
    const notify = await coMemberIds(db, meId);
    return { message: 'Profile updated.', notify };
  });
}

export async function updateLocation(pool, meId, input) {
  const me = await mustUser(pool, meId);
  const point = cleanPoint(input && input.point);
  if (!point) fail('Location is not valid.');
  const label = txt(input.label, 120) || coordLabel(point);
  const accuracyM = cleanAccuracy(input.accuracyM, Number(me.accuracy_m) || 20);
  await pool.query(
    `UPDATE users SET lat=$1, lng=$2, location_label=$3, accuracy_m=$4, location_updated_at=now(), last_seen_at=now() WHERE id=$5`,
    [point.lat, point.lng, label, accuracyM, meId],
  );
  return { message: 'Location updated.', notify: await coMemberIds(pool, meId) };
}

export async function addFavourite(pool, meId, input) {
  return withTx(pool, async (db) => {
    await mustUser(db, meId);
    const point = cleanPoint(input && input.point);
    if (!point) fail('Choose a valid place.');
    const name = txt(input.name, 80);
    if (!name) fail('Give this place a name.');
    const address = txt(input.address, 300);
    const existing = (await db.query('SELECT * FROM favourite_places WHERE user_id=$1', [meId])).rows;
    for (const row of existing) {
      if (distanceKm({ lat: Number(row.lat), lng: Number(row.lng) }, point) < 0.03) {
        return { message: 'Already in favourites.', id: row.id };
      }
    }
    if (existing.length >= 50) fail('You can save up to 50 favourite places.');
    const res = await db.query(
      `INSERT INTO favourite_places (user_id, name, address, lat, lng) VALUES ($1,$2,$3,$4,$5) RETURNING *`,
      [meId, name, address, point.lat, point.lng],
    );
    return { message: 'Saved to favourites.', id: res.rows[0].id };
  });
}

export async function removeFavourite(pool, meId, favouriteId) {
  if (!isUuid(favouriteId)) fail('Favourite not found.', 404);
  const res = await pool.query('DELETE FROM favourite_places WHERE id=$1 AND user_id=$2 RETURNING id', [
    favouriteId,
    meId,
  ]);
  if (!res.rows.length) fail('Favourite not found.', 404);
  return { message: 'Removed from favourites.' };
}

export async function setMode(pool, meId, input) {
  const me = await mustUser(pool, meId);
  const mode = input.mode;
  if (mode !== 'protect' && mode !== 'respond') fail('Choose a valid mode.');
  if (mode === 'protect' && !canProtect(me.role)) fail('Your role cannot use Protect mode.');
  if (mode === 'respond' && !canRespond(me.role)) fail('Your role cannot use Respond mode.');
  if (me.mode === mode) return { message: mode === 'protect' ? 'Protect mode is on.' : 'Respond mode is on.' };
  await pool.query('UPDATE users SET mode=$1 WHERE id=$2', [mode, meId]);
  const notify = await coMemberIds(pool, meId);
  return { message: mode === 'protect' ? 'Protect mode is on.' : 'Respond mode is on.', notify };
}

export async function setOnWatch(pool, meId, input) {
  const me = await mustUser(pool, meId);
  const value = input.onWatch === true;
  await pool.query('UPDATE users SET on_watch=$1, last_seen_at=now() WHERE id=$2', [value, meId]);
  const notify = await coMemberIds(pool, meId);
  return { message: value ? "You're back on watch." : "You're off duty. Alerts are paused.", notify };
}

export async function setPlan(pool, meId, input) {
  const plan = input.plan;
  if (plan !== 'free' && plan !== 'premium') fail('Choose a valid plan.');
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    if (me.plan === plan) {
      return { message: plan === 'premium' ? 'Premium is already active.' : 'You are already on Free.' };
    }
    if (plan === 'free') {
      await db.query(
        `UPDATE users SET plan='free',
                settings = jsonb_set(COALESCE(settings, '{}'::jsonb), '{silentSosByDefault}', 'false'::jsonb, true)
          WHERE id=$1`,
        [meId],
      );
    } else {
      await db.query("UPDATE users SET plan='premium' WHERE id=$1", [meId]);
    }
    await addNotification(db, meId, {
      type: 'system',
      title: plan === 'premium' ? 'Premium unlocked' : 'Switched to Free plan',
      body:
        plan === 'premium'
          ? 'Silent SOS, auto-SOS escalation and unlimited Circles are now available.'
          : 'Your existing Circles stay active. New Circles and Premium features need Premium.',
    });
    return { message: plan === 'premium' ? 'Premium unlocked.' : 'Switched to Free plan.' };
  });
}

export async function updateSettings(pool, meId, input) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    const merged = { ...mergeSettings(me.settings), ...sanitizeSettings(input) };
    if (me.plan !== 'premium') merged.silentSosByDefault = false;
    await db.query('UPDATE users SET settings=$1::jsonb WHERE id=$2', [JSON.stringify(merged), meId]);
    const notify = await coMemberIds(db, meId);
    return { message: 'Settings saved.', notify };
  });
}

// ---------------------------------------------------------------------------
// Circles
// ---------------------------------------------------------------------------

export async function createCircle(pool, meId, input) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    const name = txt(input.name, 60);
    if (name.length < 2) fail('Give your Circle a name.');
    const routing = input.routing === 'adminsFirst' ? 'adminsFirst' : 'allGuardians';
    const iconKey = txt(input.iconKey, 20) || 'shield';
    const colorValue = Number.isFinite(Number(input.colorValue)) ? Math.trunc(Number(input.colorValue)) : 0xffff6b7d;
    const mine = await db.query(
      'SELECT c.id, c.name FROM circles c JOIN circle_members m ON m.circle_id = c.id WHERE m.user_id = $1',
      [meId],
    );
    if (mine.rows.some((c) => c.name.toLowerCase() === name.toLowerCase())) {
      fail(`You already have a Circle called ${name}.`);
    }
    if (me.plan === 'free' && mine.rows.length > 0) {
      fail('Free plan includes one Circle. Upgrade to Premium for unlimited Circles.');
    }
    if (routing === 'adminsFirst' && me.plan !== 'premium') {
      fail('Priority guardian routing is a Premium feature. Upgrade in Plans to alert admins first.');
    }
    const code = await uniqueInviteCode(db, name);
    const res = await db.query(
      `INSERT INTO circles (name, description, icon_key, color_value, invite_code, routing, created_by)
       VALUES ($1,$2,$3,$4,$5,$6,$7) RETURNING *`,
      [name, txt(input.description, 200) || 'A private Circle for people I trust.', iconKey, colorValue, code, routing, meId],
    );
    const circle = res.rows[0];
    await db.query(
      'INSERT INTO circle_members (circle_id, user_id, role, is_admin, relationship) VALUES ($1,$2,$3,true,$4)',
      [circle.id, meId, me.role, 'You'],
    );
    await addNotification(db, meId, {
      type: 'circle',
      title: `${name} created`,
      body: 'Share your invite code, or find contacts to add family and friends faster.',
      circleId: circle.id,
    });
    return { message: `${name} is ready.`, id: circle.id };
  });
}

export async function joinCircleByCode(pool, meId, input) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    const code = normalizeInviteCode(input.code);
    if (!code) fail('Enter an invite code.');
    const found = await db.query('SELECT * FROM circles WHERE upper(invite_code) = $1', [code]);
    if (!found.rows.length) fail("That code doesn't match an active Circle. Check it and try again.");
    const circle = found.rows[0];
    if (await membership(db, circle.id, meId)) fail(`You're already in ${circle.name}.`);
    const mine = await db.query('SELECT COUNT(*)::int AS n FROM circle_members WHERE user_id = $1', [meId]);
    if (me.plan === 'free' && mine.rows[0].n > 0) {
      fail('Free plan includes one Circle. Upgrade to Premium for unlimited Circles.');
    }
    await db.query('INSERT INTO circle_members (circle_id, user_id, role) VALUES ($1,$2,$3)', [
      circle.id,
      meId,
      me.role,
    ]);
    const admins = await db.query(
      'SELECT user_id FROM circle_members WHERE circle_id = $1 AND is_admin = true AND user_id <> $2',
      [circle.id, meId],
    );
    for (const admin of admins.rows) {
      await addNotification(db, admin.user_id, {
        type: 'circle',
        title: `${me.name} joined ${circle.name}`,
        body: `${ROLE_LABELS[me.role]} · joined with an invite code. Say hello and share how you want alerts routed.`,
        circleId: circle.id,
      });
    }
    await addNotification(db, meId, {
      type: 'circle',
      title: `You joined ${circle.name}`,
      body: "You're a member now. An admin can promote you to help manage the Circle.",
      circleId: circle.id,
    });
    return { message: `Welcome to ${circle.name}.`, id: circle.id, notify: admins.rows.map((a) => a.user_id) };
  });
}

async function requireAdmin(db, circleId, meId) {
  const circle = await mustCircle(db, circleId);
  const mem = await membership(db, circle.id, meId);
  if (!mem) fail("You're not a member of this Circle.", 403);
  if (!mem.is_admin) fail('Only Circle admins can do this.', 403);
  return { circle, mem };
}

export async function updateCircleRouting(pool, meId, circleId, input) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    const { circle } = await requireAdmin(db, circleId, meId);
    const routing = input.routing === 'adminsFirst' ? 'adminsFirst' : 'allGuardians';
    if (routing === 'adminsFirst' && me.plan !== 'premium') {
      fail('Priority guardian routing is a Premium feature. Upgrade in Plans to alert admins first.');
    }
    if (circle.routing === routing) {
      return {
        message: `Routing already set to ${routing === 'allGuardians' ? 'Alert all guardians' : 'Admins first, then guardians'}.`,
      };
    }
    await db.query('UPDATE circles SET routing=$1 WHERE id=$2', [routing, circle.id]);
    return { message: 'Emergency routing updated.', notify: await coMemberIds(db, meId) };
  });
}

export async function regenerateInviteCode(pool, meId, circleId) {
  return withTx(pool, async (db) => {
    const { circle } = await requireAdmin(db, circleId, meId);
    const code = await uniqueInviteCode(db, circle.name);
    await db.query('UPDATE circles SET invite_code=$1 WHERE id=$2', [code, circle.id]);
    return { message: `New invite code: ${code}`, id: code, notify: await coMemberIds(db, meId) };
  });
}

export async function leaveCircle(pool, meId, circleId) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    const circle = await mustCircle(db, circleId);
    const mem = await membership(db, circle.id, meId);
    if (!mem) fail("You're not in this Circle.");
    const alert = await db.query("SELECT 1 FROM alerts WHERE circle_id=$1 AND status='active' LIMIT 1", [circle.id]);
    if (alert.rows.length) fail('An SOS is active in this Circle. Resolve it before leaving.');
    const journey = await db.query(
      "SELECT 1 FROM journeys WHERE circle_id=$1 AND traveler_id=$2 AND status IN ('active','overdue') LIMIT 1",
      [circle.id, meId],
    );
    if (journey.rows.length) fail('End your active journey before leaving this Circle.');
    const othersRes = await db.query('SELECT user_id, is_admin FROM circle_members WHERE circle_id=$1 AND user_id<>$2', [
      circle.id,
      meId,
    ]);
    const others = othersRes.rows;
    if (others.length === 0) {
      await db.query('DELETE FROM circles WHERE id=$1', [circle.id]);
      return { message: `You left and removed ${circle.name}.` };
    }
    if (mem.is_admin && !others.some((o) => o.is_admin)) {
      fail('Make another member an admin before you leave.');
    }
    await db.query('DELETE FROM circle_members WHERE circle_id=$1 AND user_id=$2', [circle.id, meId]);
    await db.query(
      "DELETE FROM circle_invites WHERE circle_id=$1 AND (from_user_id=$2 OR to_user_id=$2) AND status='pending'",
      [circle.id, meId],
    );
    for (const other of others) {
      await addNotification(db, other.user_id, {
        type: 'circle',
        title: `${me.name} left ${circle.name}`,
        body: 'They are no longer part of this Circle.',
        circleId: circle.id,
      });
    }
    return { message: `You left ${circle.name}.`, notify: others.map((o) => o.user_id) };
  });
}

export async function setMemberRole(pool, meId, circleId, targetId, input) {
  return withTx(pool, async (db) => {
    const { circle } = await requireAdmin(db, circleId, meId);
    const role = input.role;
    if (!Object.prototype.hasOwnProperty.call(ROLE_LABELS, role)) fail('Choose a valid role.');
    const target = await membership(db, circle.id, targetId);
    if (!target) fail('Member not found.', 404);
    if (targetId === meId) fail('Change your own role from your profile.');
    const user = await mustUser(db, targetId);
    await db.query('UPDATE circle_members SET role=$1 WHERE circle_id=$2 AND user_id=$3', [role, circle.id, targetId]);
    await addNotification(db, targetId, {
      type: 'circle',
      title: `Your role in ${circle.name} changed`,
      body: `${(await mustUser(db, meId)).name} set your Circle role to ${ROLE_LABELS[role]}.`,
      circleId: circle.id,
    });
    return {
      message: `${user.name} is now a ${ROLE_LABELS[role]}.`,
      notify: [targetId, ...(await coMemberIds(db, meId))],
    };
  });
}

export async function setMemberAdmin(pool, meId, circleId, targetId, input) {
  return withTx(pool, async (db) => {
    const { circle } = await requireAdmin(db, circleId, meId);
    const target = await membership(db, circle.id, targetId);
    if (!target) fail('Member not found.', 404);
    const makeAdmin = input.makeAdmin === true;
    const user = await mustUser(db, targetId);
    if (targetId === meId && !makeAdmin) fail("You can't remove your own admin access.");
    if (!makeAdmin && !target.is_admin) return { message: `${user.name} is not an admin.` };
    if (!makeAdmin) {
      const admins = await db.query('SELECT COUNT(*)::int AS n FROM circle_members WHERE circle_id=$1 AND is_admin=true', [
        circle.id,
      ]);
      if (admins.rows[0].n <= 1) fail('Every Circle needs at least one admin.');
    }
    await db.query('UPDATE circle_members SET is_admin=$1 WHERE circle_id=$2 AND user_id=$3', [
      makeAdmin,
      circle.id,
      targetId,
    ]);
    await addNotification(db, targetId, {
      type: 'circle',
      title: makeAdmin ? `You're now an admin of ${circle.name}` : `You're no longer an admin of ${circle.name}`,
      body: makeAdmin
        ? 'You can review invites, change roles and update emergency routing.'
        : 'A Circle admin changed your access.',
      circleId: circle.id,
    });
    return {
      message: makeAdmin ? `${user.name} is now an admin.` : `${user.name} is no longer an admin.`,
      notify: [targetId, ...(await coMemberIds(db, meId))],
    };
  });
}

export async function removeCircleMember(pool, meId, circleId, targetId) {
  return withTx(pool, async (db) => {
    const { circle } = await requireAdmin(db, circleId, meId);
    const target = await membership(db, circle.id, targetId);
    if (!target) fail('Member not found.', 404);
    if (targetId === meId) fail('Use Leave Circle to remove yourself.');
    const user = await mustUser(db, targetId);
    const activeAlert = await db.query(
      "SELECT 1 FROM alerts WHERE circle_id=$1 AND triggered_by=$2 AND status='active' LIMIT 1",
      [circle.id, targetId],
    );
    if (activeAlert.rows.length) fail(`${user.name} has an active SOS in this Circle.`);
    await db.query('DELETE FROM circle_members WHERE circle_id=$1 AND user_id=$2', [circle.id, targetId]);
    await db.query(
      "DELETE FROM circle_invites WHERE circle_id=$1 AND (to_user_id=$2 OR from_user_id=$2) AND status='pending'",
      [circle.id, targetId],
    );
    await addNotification(db, targetId, {
      type: 'circle',
      title: `You were removed from ${circle.name}`,
      body: 'A Circle admin removed you from this Circle.',
      severity: 'warning',
      circleId: circle.id,
    });
    return {
      message: `${user.name} was removed from ${circle.name}.`,
      notify: [targetId, ...(await coMemberIds(db, meId))],
    };
  });
}

// ---------------------------------------------------------------------------
// Contacts and invitations
// ---------------------------------------------------------------------------

export async function matchContacts(pool, meId, input) {
  const raw = Array.isArray(input.hashes) ? input.hashes : [];
  const hashes = [
    ...new Set(
      raw
        .filter((h) => typeof h === 'string' && /^[0-9a-f]{64}$/i.test(h))
        .map((h) => h.toLowerCase()),
    ),
  ].slice(0, 3000);
  if (!hashes.length) return { skipSync: true, extra: { matches: [] } };
  const circleId = input.circleId;
  await mustCircle(pool, circleId);
  const mem = await membership(pool, circleId, meId);
  if (!mem) fail("You're not a member of this Circle.", 403);
  const { rows } = await pool.query(
    'SELECT id, name FROM users WHERE phone_key = ANY($1::text[]) AND id <> $2 ORDER BY name ASC LIMIT 200',
    [hashes, meId],
  );
  if (!rows.length) return { skipSync: true, extra: { matches: [] } };
  const ids = rows.map((r) => r.id);
  const memberIds = new Set(
    (
      await pool.query('SELECT user_id FROM circle_members WHERE circle_id=$1 AND user_id = ANY($2::uuid[])', [
        circleId,
        ids,
      ])
    ).rows.map((r) => r.user_id),
  );
  const invitedIds = new Set(
    (
      await pool.query(
        "SELECT to_user_id FROM circle_invites WHERE circle_id=$1 AND from_user_id=$2 AND status='pending' AND to_user_id = ANY($3::uuid[])",
        [circleId, meId, ids],
      )
    ).rows.map((r) => r.to_user_id),
  );
  const incomingIds = new Set(
    (
      await pool.query(
        "SELECT from_user_id FROM circle_invites WHERE circle_id=$1 AND to_user_id=$2 AND status='pending' AND from_user_id = ANY($3::uuid[])",
        [circleId, meId, ids],
      )
    ).rows.map((r) => r.from_user_id),
  );
  const matches = rows.map((r) => ({
    id: r.id,
    name: r.name,
    alreadyMember: memberIds.has(r.id),
    invited: invitedIds.has(r.id),
    incomingInvite: incomingIds.has(r.id),
  }));
  return { skipSync: true, extra: { matches } };
}

export async function inviteContact(pool, meId, input) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    const toUserId = input.toUserId;
    if (!isUuid(toUserId) || toUserId === meId) fail('Contact not found.', 404);
    const target = await mustUser(db, toUserId);
    const circle = await mustCircle(db, input.circleId);
    if (!(await membership(db, circle.id, meId))) fail("You're not a member of this Circle.", 403);
    if (await membership(db, circle.id, toUserId)) fail(`${firstNameOf(target.name)} is already in ${circle.name}.`);
    const pending = await db.query(
      "SELECT 1 FROM circle_invites WHERE circle_id=$1 AND from_user_id=$2 AND to_user_id=$3 AND status='pending'",
      [circle.id, meId, toUserId],
    );
    if (pending.rows.length) fail(`You already invited ${firstNameOf(target.name)} to ${circle.name}.`);
    const res = await db.query(
      'INSERT INTO circle_invites (circle_id, from_user_id, to_user_id) VALUES ($1,$2,$3) RETURNING id',
      [circle.id, meId, toUserId],
    );
    await addNotification(db, toUserId, {
      type: 'circle',
      title: `${me.name} invited you to ${circle.name}`,
      body: 'Open Circles to accept or decline. Nothing is shared until you accept.',
      circleId: circle.id,
    });
    return { message: `Request sent to ${firstNameOf(target.name)}.`, id: res.rows[0].id, notify: [toUserId] };
  });
}

export async function respondInvite(pool, meId, inviteId, input) {
  return withTx(pool, async (db) => {
    if (!isUuid(inviteId)) fail('This invite is no longer available.', 404);
    const me = await mustUser(db, meId);
    const res = await db.query(
      `SELECT i.*, c.name AS circle_name FROM circle_invites i JOIN circles c ON c.id = i.circle_id
        WHERE i.id = $1 FOR UPDATE`,
      [inviteId],
    );
    const invite = res.rows[0];
    if (!invite || invite.to_user_id !== meId || invite.status !== 'pending') {
      fail('This invite is no longer available.', 404);
    }
    if (input.accept !== true) {
      await db.query("UPDATE circle_invites SET status='declined', responded_at=now() WHERE id=$1", [inviteId]);
      await addNotification(db, invite.from_user_id, {
        type: 'circle',
        title: 'Invite declined',
        body: `${me.name} declined your invite to ${invite.circle_name}.`,
        circleId: invite.circle_id,
      });
      return { message: 'Invite declined.', notify: [invite.from_user_id] };
    }
    if (await membership(db, invite.circle_id, meId)) {
      await db.query("UPDATE circle_invites SET status='accepted', responded_at=now() WHERE id=$1", [inviteId]);
      return { message: `You're already in ${invite.circle_name}.`, id: invite.circle_id };
    }
    const mine = await db.query('SELECT COUNT(*)::int AS n FROM circle_members WHERE user_id=$1', [meId]);
    if (me.plan === 'free' && mine.rows[0].n > 0) {
      fail('Free plan includes one Circle. Upgrade to Premium in Plans, or leave your current Circle first.');
    }
    await db.query('INSERT INTO circle_members (circle_id, user_id, role) VALUES ($1,$2,$3)', [
      invite.circle_id,
      meId,
      me.role,
    ]);
    await db.query("UPDATE circle_invites SET status='accepted', responded_at=now() WHERE id=$1", [inviteId]);
    await addNotification(db, invite.from_user_id, {
      type: 'circle',
      title: `${me.name} joined ${invite.circle_name}`,
      body: 'They accepted your invite. Say hello and share how you want alerts routed.',
      circleId: invite.circle_id,
    });
    await addNotification(db, meId, {
      type: 'circle',
      title: `You joined ${invite.circle_name}`,
      body: "You're a member now. An admin can promote you to help manage the Circle.",
      circleId: invite.circle_id,
    });
    const notify = new Set([invite.from_user_id]);
    const admins = await db.query(
      'SELECT user_id FROM circle_members WHERE circle_id=$1 AND is_admin=true AND user_id <> $2',
      [invite.circle_id, meId],
    );
    for (const admin of admins.rows) {
      if (admin.user_id === invite.from_user_id) continue;
      notify.add(admin.user_id);
      await addNotification(db, admin.user_id, {
        type: 'circle',
        title: `${me.name} joined ${invite.circle_name}`,
        body: 'They accepted an invite. Say hello and share how you want alerts routed.',
        circleId: invite.circle_id,
      });
    }
    return { message: `Welcome to ${invite.circle_name}.`, id: invite.circle_id, notify: [...notify] };
  });
}

// ---------------------------------------------------------------------------
// SOS alerts
// ---------------------------------------------------------------------------

export async function triggerOwnSos(pool, meId, input) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    const circle = await mustCircle(db, input.circleId);
    if (!(await membership(db, circle.id, meId))) fail("You're not a member of this Circle.");
    const loc = await saveLocationIfGiven(db, me, input);
    const existing = await db.query(
      "SELECT id FROM alerts WHERE triggered_by=$1 AND status='active' ORDER BY started_at DESC LIMIT 1",
      [meId],
    );
    if (existing.rows.length) return { skipSync: true, message: 'SOS is already active.', id: existing.rows[0].id };

    const useSilent = input.silent === true && me.plan === 'premium';
    const started = now();
    const tIso = iso(started);
    const text = useSilent
      ? 'Silent SOS sent. Please check on me discreetly.'
      : 'Emergency — I need help now. Please come to my location.';
    const members = await circleMemberRows(db, circle.id);
    const guardians = members.filter((m) => m.user_id !== meId && canRespond(m.role));
    const messages = [
      systemMessage(`${useSilent ? 'Silent SOS' : 'SOS'} alert sent to ${circle.name}. Live location shared.`, tIso),
      userMessage(me, text, iso(new Date(started.getTime() + 2))),
    ];
    if (!guardians.length) {
      messages.push(
        systemMessage(
          `No other Guardians are in ${circle.name} yet. Invite someone you trust.`,
          iso(new Date(started.getTime() + 4)),
        ),
      );
    }
    const alertId = newId();
    await db.query(
      `INSERT INTO alerts (id, circle_id, triggered_by, triggered_by_name, started_at, status, silent, kind, message, lat, lng, label, accuracy_m, responders, messages, journey_id)
       VALUES ($1,$2,$3,$4,$5,'active',$6,'manual',$7,$8,$9,$10,$11,'[]'::jsonb,$12::jsonb,NULL)`,
      [
        alertId,
        circle.id,
        meId,
        me.name,
        tIso,
        useSilent,
        text,
        loc.lat,
        loc.lng,
        loc.label,
        loc.accuracyM,
        JSON.stringify(messages),
      ],
    );
    for (const guardian of guardians) {
      await addNotification(db, guardian.user_id, {
        type: 'sos',
        title: `${me.name} needs help`,
        body: `SOS in ${circle.name} · ${loc.label}`,
        severity: 'critical',
        alertId,
        circleId: circle.id,
      });
    }
    await addNotification(db, meId, {
      type: 'sos',
      title: useSilent ? 'Silent SOS active' : 'SOS is active',
      body: `${circle.name} has your live location. Help is on the way.`,
      severity: 'critical',
      alertId,
      circleId: circle.id,
    });
    return {
      message: useSilent ? 'Silent SOS sent.' : `SOS sent to ${circle.name}.`,
      id: alertId,
      notify: members.map((m) => m.user_id),
    };
  });
}

export async function setResponderStatus(pool, meId, alertId, input) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    const status = input.status;
    if (!RESPONDER_LABELS[status]) fail('Choose a valid response status.');
    if (!isUuid(alertId)) fail('SOS not found.', 404);
    const alert = (await db.query('SELECT * FROM alerts WHERE id=$1 FOR UPDATE', [alertId])).rows[0];
    if (!alert) fail('SOS not found.', 404);
    if (alert.status !== 'active') fail('This SOS has ended.');
    if (alert.triggered_by === meId) fail("You can't set a responder status on your own SOS.");
    const circle = await mustCircle(db, alert.circle_id);
    const mem = await membership(db, circle.id, meId);
    if (!mem) fail("You're not a member of this Circle.");
    if (!canRespond(mem.role)) fail('Only Guardians can respond to an SOS.');
    if (!me.on_watch) fail('Go on watch to respond to an SOS.');
    const loc = await saveLocationIfGiven(db, me, input);

    const tIso = nowIso();
    const alertPoint = { lat: Number(alert.lat), lng: Number(alert.lng) };
    const myPoint = { lat: loc.lat, lng: loc.lng };
    const km = status === 'arrived' ? 0.05 : distanceKm(myPoint, alertPoint);
    const eta = etaForPoint(myPoint, alertPoint, status);
    const responder = {
      memberId: meId,
      name: me.name,
      status,
      etaMinutes: eta,
      distanceKm: km,
      updatedAt: tIso,
      note: status === 'unable' ? 'Not able to respond right now.' : null,
    };
    const responders = [
      ...(Array.isArray(alert.responders) ? alert.responders : []).filter((r) => r.memberId !== meId),
      responder,
    ];

    let systemText;
    let title;
    let body;
    let severity = 'info';
    if (status === 'onMyWay') {
      systemText = `${me.name} is on the way · ETA ${eta} min.`;
      title = `${me.name} is on the way`;
      body = `ETA ${eta} min · ${circle.name}`;
    } else if (status === 'checkingIn') {
      systemText = `${me.name} is checking in · about ${eta} min away.`;
      title = `${me.name} is checking in`;
      body = `About ${eta} min away · ${circle.name}`;
    } else if (status === 'arrived') {
      systemText = `${me.name} has arrived on scene.`;
      title = `${me.name} has arrived`;
      body = `A Guardian is with ${firstNameOf(alert.triggered_by_name)} now.`;
      severity = 'warning';
    } else {
      systemText = `${me.name} is unable to respond right now.`;
      title = `${me.name} can't respond`;
      body = 'Another Guardian is still responding.';
      severity = 'warning';
    }
    const messages = [...(alert.messages ?? []), systemMessage(systemText, tIso)];
    await db.query('UPDATE alerts SET responders=$1::jsonb, messages=$2::jsonb WHERE id=$3', [
      JSON.stringify(responders),
      JSON.stringify(messages),
      alertId,
    ]);
    const members = await circleMemberRows(db, circle.id);
    for (const member of members) {
      if (member.user_id === meId) continue;
      await addNotification(db, member.user_id, {
        type: 'response',
        title,
        body,
        severity,
        alertId,
        circleId: circle.id,
      });
    }
    await addNotification(db, meId, {
      type: 'response',
      title: status === 'unable' ? 'You marked yourself unavailable' : `You're marked "${RESPONDER_SHORT[status]}"`,
      body:
        status === 'onMyWay'
          ? `ETA ${eta} min to ${alert.label}. ${alert.triggered_by_name} can see your update.`
          : `${alert.triggered_by_name} and the Circle can see your update.`,
      severity: 'info',
      alertId,
      circleId: circle.id,
      read: true,
    });
    return {
      message: `Response updated: ${RESPONDER_LABELS[status]}.`,
      notify: members.map((m) => m.user_id),
    };
  });
}

export async function sendSosMessage(pool, meId, alertId, input) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    if (!isUuid(alertId)) fail('SOS not found.', 404);
    const alert = (await db.query('SELECT * FROM alerts WHERE id=$1 FOR UPDATE', [alertId])).rows[0];
    if (!alert) fail('SOS not found.', 404);
    if (alert.status !== 'active') fail('This chat is archived.');
    const circle = await mustCircle(db, alert.circle_id);
    if (!(await membership(db, circle.id, meId))) fail("You're not a member of this Circle.");
    const shareLocation = input.shareLocation === true;
    const loc = shareLocation ? await saveLocationIfGiven(db, me, input) : null;
    let body = txt(input.text, 1000);
    if (shareLocation) body = body || `Shared my live location · ${loc.label}`;
    if (!body) fail('Write a message first.');
    const message = userMessage(me, body, nowIso(), {
      quickReply: input.quickReply === true,
      location: shareLocation,
      point: shareLocation ? { lat: loc.lat, lng: loc.lng } : null,
      locationLabel: shareLocation ? loc.label : null,
    });
    const messages = [...(alert.messages ?? []), message];
    await db.query('UPDATE alerts SET messages=$1::jsonb WHERE id=$2', [JSON.stringify(messages), alertId]);
    const members = await circleMemberRows(db, circle.id);
    for (const member of members) {
      if (member.user_id === meId) continue;
      await addNotification(db, member.user_id, {
        type: 'response',
        title: `${me.name} replied`,
        body: body.slice(0, 140),
        severity: 'info',
        alertId,
        circleId: circle.id,
      });
    }
    return { message: 'Message sent.', notify: members.map((m) => m.user_id) };
  });
}

export async function resolveAlert(pool, meId, alertId) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    if (!isUuid(alertId)) fail('SOS not found.', 404);
    const alert = (await db.query('SELECT * FROM alerts WHERE id=$1 FOR UPDATE', [alertId])).rows[0];
    if (!alert) fail('SOS not found.', 404);
    if (alert.status !== 'active') fail('This SOS is already closed.');
    const mem = await membership(db, alert.circle_id, meId);
    const isVictim = alert.triggered_by === meId;
    if (!isVictim && !(mem && mem.is_admin)) {
      fail('Only the person who triggered this SOS or a Circle admin can close it.', 403);
    }
    const circle = await mustCircle(db, alert.circle_id);
    const tIso = nowIso();
    const systemText = isVictim
      ? `${me.name} marked themselves safe. Chat archived.`
      : `SOS closed by ${me.name} (Circle admin). Chat archived.`;
    const messages = [...(alert.messages ?? []), systemMessage(systemText, tIso)];
    await db.query("UPDATE alerts SET status='resolved', ended_at=$1, messages=$2::jsonb WHERE id=$3", [
      tIso,
      JSON.stringify(messages),
      alertId,
    ]);
    const members = await circleMemberRows(db, circle.id);
    for (const member of members) {
      if (member.user_id === meId) continue;
      await addNotification(db, member.user_id, {
        type: 'sos',
        title: isVictim ? `${alert.triggered_by_name} is safe` : `${alert.triggered_by_name}'s SOS was closed`,
        body: `The alert in ${circle.name} has ended. The emergency chat is archived.`,
        severity: 'info',
        alertId,
        circleId: circle.id,
      });
    }
    return { message: 'SOS closed. Chat archived.', notify: members.map((m) => m.user_id) };
  });
}

export async function toggleAlertSilent(pool, meId, alertId) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    if (!isUuid(alertId)) fail('SOS not found.', 404);
    const alert = (await db.query('SELECT * FROM alerts WHERE id=$1 FOR UPDATE', [alertId])).rows[0];
    if (!alert) fail('SOS not found.', 404);
    if (alert.status !== 'active') fail('This SOS has ended.');
    if (alert.triggered_by !== meId) fail('Only the person who triggered this SOS can change silent mode.', 403);
    const nextSilent = !alert.silent;
    const messages = [
      ...(alert.messages ?? []),
      systemMessage(
        nextSilent
          ? 'Alert sounds muted for this SOS. Guardians still receive alerts.'
          : 'Alert sounds are back on for this SOS.',
        nowIso(),
      ),
    ];
    await db.query('UPDATE alerts SET silent=$1, messages=$2::jsonb WHERE id=$3', [
      nextSilent,
      JSON.stringify(messages),
      alertId,
    ]);
    return {
      message: nextSilent ? 'Silent mode is on for this SOS.' : 'Alert sounds are back on.',
      notify: await coMemberIds(db, meId),
    };
  });
}

export async function nudgeResponders(pool, meId, alertId) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    if (!isUuid(alertId)) fail('SOS not found.', 404);
    const alert = (await db.query('SELECT * FROM alerts WHERE id=$1 FOR UPDATE', [alertId])).rows[0];
    if (!alert) fail('SOS not found.', 404);
    if (alert.status !== 'active') fail('This SOS has ended.');
    if (alert.triggered_by !== meId) fail('Only the person who triggered this SOS can nudge responders.', 403);
    const circle = await mustCircle(db, alert.circle_id);
    const messages = [...(alert.messages ?? []), systemMessage('You asked everyone for an update.', nowIso())];
    await db.query('UPDATE alerts SET messages=$1::jsonb WHERE id=$2', [JSON.stringify(messages), alertId]);
    const members = await circleMemberRows(db, circle.id);
    for (const member of members) {
      if (member.user_id === meId) continue;
      await addNotification(db, member.user_id, {
        type: 'response',
        title: `${me.name} asked for an update`,
        body: `Reply in the Command Center · ${circle.name}`,
        severity: 'warning',
        alertId,
        circleId: circle.id,
      });
    }
    return { message: 'Update request sent to responders.', notify: members.map((m) => m.user_id) };
  });
}

// ---------------------------------------------------------------------------
// Journeys
// ---------------------------------------------------------------------------

export async function startJourney(pool, meId, input) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    const active = await db.query(
      "SELECT id FROM journeys WHERE traveler_id=$1 AND status IN ('active','overdue') LIMIT 1",
      [meId],
    );
    if (active.rows.length) fail('You already have an active journey. Check in or end it first.');
    const circle = await mustCircle(db, input.circleId);
    if (!(await membership(db, circle.id, meId))) fail('Choose a Circle you belong to.');
    const autoSos = input.autoSosOnMiss === true;
    if (autoSos && me.plan !== 'premium') fail('Auto-SOS escalation is a Premium feature.');
    const title = txt(input.title, 80) || 'My journey';
    const dest = input.destination || {};
    if (!Number.isFinite(Number(dest.lat)) || !Number.isFinite(Number(dest.lng))) fail('Choose a destination.');
    const destination = { lat: Number(dest.lat), lng: Number(dest.lng) };
    const destinationName = txt(input.destinationName, 120) || 'Destination';
    const destinationPresetId = txt(input.destinationPresetId, 40);
    const loc = await saveLocationIfGiven(db, me, input);
    const startPoint = { lat: loc.lat, lng: loc.lng };
    if (distanceKm(startPoint, destination) < 0.2) {
      fail('Choose a destination farther from your current location.');
    }
    const allowed = [1, 5, 10, 15, 30];
    const interval = allowed.includes(Number(input.intervalMinutes)) ? Number(input.intervalMinutes) : 10;
    const estimated = Math.min(Math.max(Number(input.estimatedMinutes) || 20, 1), 600);
    let route = cleanRoute(input.route);
    if (route.length < 2) route = [startPoint, destination];
    const t = new Date();
    const tIso = iso(t);
    const expectedIso = iso(new Date(t.getTime() + estimated * 60000));
    const nextIso = iso(new Date(t.getTime() + interval * 60000));
    const shareRoute = input.shareRoute !== false;
    const events = [
      {
        id: newId(),
        kind: 'started',
        at: tIso,
        label: 'Journey started',
        note: `${circle.name} notified. ${shareRoute ? 'Live route sharing is on.' : 'Route sharing is off; check-ins still share your position.'}`,
        point: startPoint,
      },
    ];
    const id = newId();
    await db.query(
      `INSERT INTO journeys (id, traveler_id, traveler_name, title, destination_name, destination_preset_id, dest_lat, dest_lng, circle_id, started_at, expected_arrival_at, check_in_interval_minutes, next_check_in_at, last_check_in_at, status, auto_sos_on_miss, share_route, route, events)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$10,'active',$14,$15,$16::jsonb,$17::jsonb)`,
      [
        id,
        meId,
        me.name,
        title,
        destinationName,
        destinationPresetId,
        destination.lat,
        destination.lng,
        circle.id,
        tIso,
        expectedIso,
        interval,
        nextIso,
        autoSos,
        shareRoute,
        JSON.stringify(route),
        JSON.stringify(events),
      ],
    );
    const members = await circleMemberRows(db, circle.id);
    for (const member of members) {
      if (member.user_id === meId) continue;
      await addNotification(db, member.user_id, {
        type: 'journey',
        title: `${me.name} started a journey`,
        body: `${title} · ${circle.name}. ${shareRoute ? 'Live route is on.' : 'Check-ins are on.'}`,
        severity: 'info',
        journeyId: id,
        circleId: circle.id,
      });
    }
    await addNotification(db, meId, {
      type: 'journey',
      title: 'Journey started',
      body: `${circle.name} is watching your ${title.toLowerCase()}.`,
      severity: 'info',
      journeyId: id,
      circleId: circle.id,
      read: true,
    });
    return {
      message: `Journey started. ${circle.name} is watching.`,
      id,
      notify: members.map((m) => m.user_id),
    };
  });
}

async function closeJourneySos(db, alertId, systemText, memberRows, travelerId, title, body) {
  if (!alertId) return false;
  const alert = (await db.query("SELECT * FROM alerts WHERE id=$1 AND status='active'", [alertId])).rows[0];
  if (!alert) return false;
  const messages = [...(alert.messages ?? []), systemMessage(systemText, nowIso())];
  await db.query("UPDATE alerts SET status='resolved', ended_at=now(), messages=$1::jsonb WHERE id=$2", [
    JSON.stringify(messages),
    alertId,
  ]);
  for (const member of memberRows) {
    if (member.user_id === travelerId) continue;
    await addNotification(db, member.user_id, {
      type: 'sos',
      title,
      body,
      severity: 'info',
      alertId,
      circleId: alert.circle_id,
    });
  }
  return true;
}

export async function checkInJourney(pool, meId, journeyId, input = {}) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    if (!isUuid(journeyId)) fail('Journey not found.', 404);
    const journey = (await db.query('SELECT * FROM journeys WHERE id=$1 FOR UPDATE', [journeyId])).rows[0];
    if (!journey) fail('Journey not found.', 404);
    if (journey.traveler_id !== meId) fail('Only the traveler can check in.', 403);
    if (journey.status !== 'active' && journey.status !== 'overdue') fail('This journey has already ended.');
    const circle = await mustCircle(db, journey.circle_id);
    const t = new Date();
    const tIso = iso(t);
    const share = mergeSettings(me.settings).shareCheckIns;
    const loc = share ? await saveLocationIfGiven(db, me, input) : null;
    const point = loc ? { lat: loc.lat, lng: loc.lng } : journeyPointAt(journey, t);
    const nextIso = iso(new Date(t.getTime() + Number(journey.check_in_interval_minutes) * 60000));
    const events = [
      ...(journey.events ?? []),
      {
        id: newId(),
        kind: 'checkIn',
        at: tIso,
        label: 'Checked in safely',
        note: share
          ? `${circle.name} notified. Next check-in in ${journey.check_in_interval_minutes} min.`
          : 'Check-in confirmed. Location stays private while check-in sharing is off.',
        point,
      },
    ];
    const members = await circleMemberRows(db, circle.id);
    await closeJourneySos(
      db,
      journey.sos_alert_id,
      `${me.name} checked in safely. Auto-SOS closed. Chat archived.`,
      members,
      meId,
      'Auto-SOS closed',
      `${me.name} checked in safely. ${circle.name} has been told.`,
    );
    await db.query(
      "UPDATE journeys SET status='active', last_check_in_at=$1, next_check_in_at=$2, events=$3::jsonb WHERE id=$4",
      [tIso, nextIso, JSON.stringify(events), journey.id],
    );
    for (const member of members) {
      if (member.user_id === meId) continue;
      await addNotification(db, member.user_id, {
        type: 'checkin',
        title: `${me.name} checked in safely`,
        body: share
          ? `${journey.title} · Next check-in in ${journey.check_in_interval_minutes} min.`
          : `${journey.title} · Location stays private.`,
        severity: 'info',
        journeyId: journey.id,
        circleId: circle.id,
      });
    }
    await addNotification(db, meId, {
      type: 'checkin',
      title: 'Check-in confirmed',
      body: `${circle.name} knows you're safe. Next check-in in ${journey.check_in_interval_minutes} min.`,
      severity: 'info',
      journeyId: journey.id,
      circleId: circle.id,
      read: true,
    });
    return {
      message: `Checked in. Next check-in in ${journey.check_in_interval_minutes} min.`,
      notify: members.map((m) => m.user_id),
    };
  });
}

export async function markJourneyArrived(pool, meId, journeyId) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    if (!isUuid(journeyId)) fail('Journey not found.', 404);
    const journey = (await db.query('SELECT * FROM journeys WHERE id=$1 FOR UPDATE', [journeyId])).rows[0];
    if (!journey) fail('Journey not found.', 404);
    if (journey.traveler_id !== meId) fail('Only the traveler can end this journey.', 403);
    if (journey.status !== 'active' && journey.status !== 'overdue') fail('This journey has already ended.');
    const circle = await mustCircle(db, journey.circle_id);
    const t = new Date();
    const tIso = iso(t);
    const events = [
      ...(journey.events ?? []),
      {
        id: newId(),
        kind: 'arrived',
        at: tIso,
        label: 'Arrived safely',
        note: `${circle.name} was told you arrived at ${journey.destination_name}.`,
        point: { lat: Number(journey.dest_lat), lng: Number(journey.dest_lng) },
      },
    ];
    const members = await circleMemberRows(db, circle.id);
    await closeJourneySos(
      db,
      journey.sos_alert_id,
      `${me.name} arrived safely. Auto-SOS closed. Chat archived.`,
      members,
      meId,
      'Auto-SOS closed',
      `${me.name} arrived safely. ${circle.name} has been told.`,
    );
    await db.query(
      "UPDATE journeys SET status='arrived', ended_at=$1, next_check_in_at=$1, last_check_in_at=$1, events=$2::jsonb WHERE id=$3",
      [tIso, JSON.stringify(events), journey.id],
    );
    await db.query('UPDATE users SET lat=$1, lng=$2, location_label=$3, location_updated_at=$4 WHERE id=$5', [
      Number(journey.dest_lat),
      Number(journey.dest_lng),
      journey.destination_name,
      tIso,
      meId,
    ]);
    for (const member of members) {
      if (member.user_id === meId) continue;
      await addNotification(db, member.user_id, {
        type: 'journey',
        title: `${me.name} arrived safely`,
        body: `${journey.title} · ${journey.destination_name}`,
        severity: 'info',
        journeyId: journey.id,
        circleId: circle.id,
      });
    }
    await addNotification(db, meId, {
      type: 'journey',
      title: "You've arrived",
      body: `${circle.name} has been told you arrived safely at ${journey.destination_name}.`,
      severity: 'info',
      journeyId: journey.id,
      circleId: circle.id,
      read: true,
    });
    return { message: `Arrival shared with ${circle.name}.`, notify: members.map((m) => m.user_id) };
  });
}

export async function cancelJourney(pool, meId, journeyId) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    if (!isUuid(journeyId)) fail('Journey not found.', 404);
    const journey = (await db.query('SELECT * FROM journeys WHERE id=$1 FOR UPDATE', [journeyId])).rows[0];
    if (!journey) fail('Journey not found.', 404);
    if (journey.traveler_id !== meId) fail('Only the traveler can end this journey.', 403);
    if (journey.status !== 'active' && journey.status !== 'overdue') fail('This journey has already ended.');
    const circle = await mustCircle(db, journey.circle_id);
    const t = new Date();
    const tIso = iso(t);
    const events = [
      ...(journey.events ?? []),
      {
        id: newId(),
        kind: 'cancelled',
        at: tIso,
        label: 'Journey ended',
        note: `You ended this journey. ${circle.name} was told tracking stopped.`,
        point: { lat: Number(me.lat), lng: Number(me.lng) },
      },
    ];
    const members = await circleMemberRows(db, circle.id);
    await closeJourneySos(
      db,
      journey.sos_alert_id,
      `${me.name} cancelled the journey. Auto-SOS closed. Chat archived.`,
      members,
      meId,
      'Auto-SOS closed',
      `${me.name} ended the journey. ${circle.name} has been told.`,
    );
    await db.query("UPDATE journeys SET status='cancelled', ended_at=$1, next_check_in_at=$1, events=$2::jsonb WHERE id=$3", [
      tIso,
      JSON.stringify(events),
      journey.id,
    ]);
    for (const member of members) {
      if (member.user_id === meId) continue;
      await addNotification(db, member.user_id, {
        type: 'journey',
        title: `${me.name} ended a journey`,
        body: `${journey.title} · Tracking stopped.`,
        severity: 'info',
        journeyId: journey.id,
        circleId: circle.id,
      });
    }
    await addNotification(db, meId, {
      type: 'journey',
      title: 'Journey ended',
      body: `You ended the journey. ${circle.name} has been told.`,
      severity: 'info',
      journeyId: journey.id,
      circleId: circle.id,
      read: true,
    });
    return { message: `Journey ended. ${circle.name} has been told.`, notify: members.map((m) => m.user_id) };
  });
}

export async function nudgeTraveler(pool, meId, journeyId) {
  return withTx(pool, async (db) => {
    const me = await mustUser(db, meId);
    if (!isUuid(journeyId)) fail('Journey not found.', 404);
    const journey = (await db.query('SELECT * FROM journeys WHERE id=$1', [journeyId])).rows[0];
    if (!journey) fail('Journey not found.', 404);
    if (journey.traveler_id === meId) fail("You can't nudge yourself.");
    if (journey.status !== 'active' && journey.status !== 'overdue') fail('This journey has ended.');
    if (!(await membership(db, journey.circle_id, meId))) fail("You're not a member of this Circle.", 403);
    await addNotification(db, journey.traveler_id, {
      type: 'journey',
      title: `${me.name} sent a reminder`,
      body: `Nudge to check in on "${journey.title}".`,
      severity: 'info',
      journeyId: journey.id,
      circleId: journey.circle_id,
    });
    return {
      message: `Reminder sent to ${firstNameOf(journey.traveler_name)}.`,
      notify: [journey.traveler_id],
    };
  });
}

async function processMissedJourney(db, journey, at) {
  if (journey.status !== 'active') return null;
  const circle = (await db.query('SELECT * FROM circles WHERE id=$1', [journey.circle_id])).rows[0];
  if (!circle) {
    await db.query("UPDATE journeys SET status='cancelled', ended_at=$1 WHERE id=$2", [iso(at), journey.id]);
    return null;
  }
  const traveler = (await db.query('SELECT * FROM users WHERE id=$1', [journey.traveler_id])).rows[0];
  if (!traveler) return null;
  const tIso = iso(at);
  const point = { lat: Number(traveler.lat), lng: Number(traveler.lng) };
  const cName = circle.name;
  const events = [
    ...(journey.events ?? []),
    {
      id: newId(),
      kind: 'missed',
      at: tIso,
      label: 'Check-in missed',
      note: `Guardians in ${cName} were alerted. Check in now or send an SOS.`,
      point,
    },
  ];
  const members = await circleMemberRows(db, circle.id);
  const notify = new Set(members.map((m) => m.user_id));
  await addNotification(db, journey.traveler_id, {
    type: 'checkin',
    title: 'Check-in missed',
    body: `${cName} has been alerted. Check in now or send an SOS.`,
    severity: 'warning',
    journeyId: journey.id,
    circleId: circle.id,
  });
  for (const member of members) {
    if (member.user_id === journey.traveler_id) continue;
    await addNotification(db, member.user_id, {
      type: 'checkin',
      title: `${firstNameOf(journey.traveler_name)} missed a check-in`,
      body: `${journey.title} · ${cName}. Nudge her or check on her now.`,
      severity: 'critical',
      journeyId: journey.id,
      circleId: circle.id,
    });
  }
  let sosAlertId = journey.sos_alert_id ?? null;
  if (journey.auto_sos_on_miss) {
    const existing = await db.query("SELECT id FROM alerts WHERE journey_id=$1 AND status='active' LIMIT 1", [
      journey.id,
    ]);
    if (existing.rows.length) {
      sosAlertId = existing.rows[0].id;
    } else {
      const alertId = newId();
      const text = `Missed journey check-in for "${journey.title}". Auto-SOS started — please check on me.`;
      const label = traveler.location_label || coordLabel(point);
      const messages = [
        systemMessage(`SOS alert sent to ${cName}. Live location shared.`, tIso),
        userMessage(traveler, text, iso(new Date(at.getTime() + 1))),
      ];
      await db.query(
        `INSERT INTO alerts (id, circle_id, triggered_by, triggered_by_name, started_at, status, silent, kind, message, lat, lng, label, accuracy_m, responders, messages, journey_id)
         VALUES ($1,$2,$3,$4,$5,'active',false,'journey',$6,$7,$8,$9,$10,'[]'::jsonb,$11::jsonb,$12)`,
        [
          alertId,
          circle.id,
          traveler.id,
          traveler.name,
          tIso,
          text,
          point.lat,
          point.lng,
          label,
          Number(traveler.accuracy_m),
          JSON.stringify(messages),
          journey.id,
        ],
      );
      sosAlertId = alertId;
      events.push({
        id: newId(),
        kind: 'sosTriggered',
        at: iso(new Date(at.getTime() + 2)),
        label: 'Auto-SOS started',
        note: `${cName} can now see live location and respond.`,
        point,
      });
      for (const member of members) {
        if (member.user_id === journey.traveler_id) continue;
        if (!canRespond(member.role)) continue;
        await addNotification(db, member.user_id, {
          type: 'sos',
          title: `${traveler.name} needs help`,
          body: `SOS in ${cName} · ${label}`,
          severity: 'critical',
          alertId,
          circleId: circle.id,
        });
      }
      await addNotification(db, journey.traveler_id, {
        type: 'sos',
        title: 'Auto-SOS started',
        body: `You missed a check-in. ${cName} has your live location.`,
        severity: 'critical',
        alertId,
        circleId: circle.id,
      });
    }
  }
  await db.query(
    "UPDATE journeys SET status='overdue', missed_count=missed_count+1, events=$1::jsonb, sos_alert_id=$2 WHERE id=$3",
    [JSON.stringify(events), sosAlertId, journey.id],
  );
  return { notify: [...notify], alertId: sosAlertId };
}

/** Server-side safety loop: missed check-ins and auto-SOS run even when the app is closed. */
export async function processDueJourneys(pool) {
  const due = (
    await pool.query(
      "SELECT * FROM journeys WHERE status='active' AND next_check_in_at <= now() ORDER BY next_check_in_at ASC LIMIT 25",
    )
  ).rows;
  const notify = new Set();
  for (const row of due) {
    try {
      const res = await withTx(pool, async (db) => {
        const fresh = (await db.query('SELECT * FROM journeys WHERE id=$1 FOR UPDATE', [row.id])).rows[0];
        if (!fresh || fresh.status !== 'active') return null;
        return processMissedJourney(db, fresh, new Date());
      });
      if (res?.notify) res.notify.forEach((id) => notify.add(id));
    } catch (error) {
      console.error('Could not process journey', row.id, error.message);
    }
  }
  return { notify: [...notify], processed: due.length };
}

export async function simulateMissedCheckIn(pool, meId, journeyId) {
  return withTx(pool, async (db) => {
    await mustUser(db, meId);
    if (!isUuid(journeyId)) fail('Journey not found.', 404);
    const journey = (await db.query('SELECT * FROM journeys WHERE id=$1 FOR UPDATE', [journeyId])).rows[0];
    if (!journey) fail('Journey not found.', 404);
    if (journey.traveler_id !== meId) fail('Only the traveler can miss a check-in.', 403);
    if (journey.status !== 'active') fail('This journey is not waiting for a check-in.');
    const res = await processMissedJourney(db, journey, new Date());
    if (!res) fail('Check-in could not be processed.');
    return {
      message: journey.auto_sos_on_miss
        ? 'Check-in missed. Auto-SOS is now active.'
        : 'Check-in missed. Guardians have been alerted.',
      notify: res.notify,
    };
  });
}

// ---------------------------------------------------------------------------
// Notifications
// ---------------------------------------------------------------------------

export async function updateNotifications(pool, meId, input) {
  if (input.all === true) {
    await pool.query('UPDATE notifications SET read=true WHERE user_id=$1 AND read=false', [meId]);
    return { skipSync: true, message: 'All notifications marked as read.' };
  }
  if (input.clearRead === true) {
    await pool.query('DELETE FROM notifications WHERE user_id=$1 AND read=true', [meId]);
    return { skipSync: true, message: 'Read notifications cleared.' };
  }
  if (isUuid(input.id)) {
    await pool.query('UPDATE notifications SET read=true WHERE id=$1 AND user_id=$2', [input.id, meId]);
  }
  return { skipSync: true, message: 'Notification updated.' };
}
