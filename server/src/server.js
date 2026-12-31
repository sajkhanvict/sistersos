import http from 'node:http';

import express from 'express';
import { WebSocketServer } from 'ws';

import * as logic from './logic.js';
import { ApiError, hashToken } from './logic.js';

export function createHub() {
  /** @type {Map<string, Set<import('ws').WebSocket>>} */
  const sockets = new Map();
  return {
    add(userId, ws) {
      if (!sockets.has(userId)) sockets.set(userId, new Set());
      sockets.get(userId).add(ws);
    },
    remove(userId, ws) {
      const set = sockets.get(userId);
      if (!set) return;
      set.delete(ws);
      if (set.size === 0) sockets.delete(userId);
    },
    notifyUsers(userIds) {
      let sent = 0;
      for (const userId of new Set(userIds)) {
        const set = sockets.get(userId);
        if (!set) continue;
        for (const ws of set) {
          if (ws.readyState === 1) {
            ws.send(JSON.stringify({ type: 'sync' }));
            sent++;
          }
        }
      }
      return sent;
    },
    connectionCount() {
      let count = 0;
      for (const set of sockets.values()) count += set.size;
      return count;
    },
    closeAll() {
      for (const set of sockets.values()) {
        for (const ws of set) {
          try {
            ws.close(4001, 'Server closed');
          } catch {
            // Ignore close errors.
          }
        }
      }
      sockets.clear();
    },
  };
}

/** Simple in-memory sliding-window limiter keyed by account, email or IP. */
function createRateLimiter({ windowMs, max }) {
  const hits = new Map();
  return {
    hit(key) {
      const now = Date.now();
      if (hits.size > 5000) {
        for (const [k, entry] of hits) {
          if (entry.resetAt <= now) hits.delete(k);
        }
      }
      const entry = hits.get(key);
      if (!entry || entry.resetAt <= now) {
        hits.set(key, { count: 1, resetAt: now + windowMs });
        return true;
      }
      entry.count += 1;
      return entry.count <= max;
    },
  };
}

export function createServer({ pool, tickMs = 2000, autoTick = true, logger = console, rateLimit = true }) {
  const app = express();
  const hub = createHub();
  const rateLimiters = rateLimit
    ? {
        signupIp: createRateLimiter({ windowMs: 10 * 60 * 1000, max: 120 }),
        signinIp: createRateLimiter({ windowMs: 10 * 60 * 1000, max: 80 }),
        signinEmail: createRateLimiter({ windowMs: 10 * 60 * 1000, max: 12 }),
        contactsMatch: createRateLimiter({ windowMs: 5 * 60 * 1000, max: 40 }),
      }
    : null;
  app.disable('x-powered-by');
  app.use(express.json({ limit: '1024kb' }));
  app.use((req, res, next) => {
    res.setHeader('Access-Control-Allow-Origin', '*');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PATCH, DELETE, OPTIONS');
    if (req.method === 'OPTIONS') return res.sendStatus(204);
    next();
  });

  app.get('/health', async (req, res) => {
    try {
      await pool.query('SELECT 1');
      res.json({ ok: true, service: 'sistersos-api', time: new Date().toISOString() });
    } catch (error) {
      res.status(503).json({ ok: false, message: 'Database is not reachable.' });
    }
  });

  const requireAuth = async (req, res, next) => {
    try {
      const header = req.headers.authorization || '';
      const token = header.startsWith('Bearer ') ? header.slice(7).trim() : '';
      if (!token) throw new ApiError(401, 'Sign in to continue.');
      const tokenHash = hashToken(token);
      const user = await logic.getSessionUser(pool, tokenHash);
      if (!user) throw new ApiError(401, 'Your session has expired. Sign in again.');
      req.user = user;
      req.tokenHash = tokenHash;
      next();
    } catch (error) {
      next(error);
    }
  };

  /** Wraps a mutation: runs it, tells other connected clients, and returns a fresh sync snapshot. */
  const action = (fn) => async (req, res, next) => {
    try {
      const result =
        (await fn({
          pool,
          meId: req.user.id,
          tokenHash: req.tokenHash,
          body: req.body || {},
          params: req.params || {},
        })) || {};
      if (Array.isArray(result.notify) && result.notify.length) {
        hub.notifyUsers(result.notify.filter((id) => id && id !== req.user.id));
      }
      const payload = {
        ok: true,
        message: result.message || 'Done.',
        id: result.id ?? null,
        ...(result.extra || {}),
      };
      if (result.token) payload.token = result.token;
      if (result.sync) payload.sync = result.sync;
      if (!result.skipSync) payload.sync = await logic.getSyncSnapshot(pool, req.user.id);
      res.json(payload);
    } catch (error) {
      next(error);
    }
  };

  // --- Auth ---------------------------------------------------------------

  app.post('/api/auth/signup', async (req, res, next) => {
    try {
      if (rateLimiters && !rateLimiters.signupIp.hit(req.ip || 'unknown')) {
        throw new ApiError(429, 'Too many attempts. Wait a few minutes and try again.');
      }
      const result = await logic.signUp(pool, req.body || {});
      if (result.notify?.length) hub.notifyUsers(result.notify);
      const sync = await logic.getSyncSnapshot(pool, result.userId);
      res.json({ ok: true, token: result.token, message: result.message, sync });
    } catch (error) {
      next(error);
    }
  });

  app.post('/api/auth/signin', async (req, res, next) => {
    try {
      const body = req.body || {};
      const emailKey = typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';
      if (
        rateLimiters &&
        (!rateLimiters.signinIp.hit(req.ip || 'unknown') || (emailKey && !rateLimiters.signinEmail.hit(emailKey)))
      ) {
        throw new ApiError(429, 'Too many sign-in attempts. Wait a few minutes and try again.');
      }
      const result = await logic.signIn(pool, body);
      const sync = await logic.getSyncSnapshot(pool, result.userId);
      res.json({ ok: true, token: result.token, message: result.message, sync });
    } catch (error) {
      next(error);
    }
  });

  app.post(
    '/api/auth/signout',
    requireAuth,
    action(async ({ pool: db, tokenHash }) => logic.signOut(db, tokenHash)),
  );

  // --- Everything below needs a session -----------------------------------

  app.use('/api', requireAuth);

  app.get(
    '/api/sync',
    action(async ({ pool: db, meId }) => ({
      skipSync: true,
      sync: await logic.getSyncSnapshot(db, meId),
      message: 'Synced.',
    })),
  );

  app.post('/api/profile', action(({ pool: db, meId, body }) => logic.updateProfile(db, meId, body)));
  app.post('/api/location', action(({ pool: db, meId, body }) => logic.updateLocation(db, meId, body)));
  app.post('/api/favourites', action(({ pool: db, meId, body }) => logic.addFavourite(db, meId, body)));
  app.delete(
    '/api/favourites/:id',
    action(({ pool: db, meId, params }) => logic.removeFavourite(db, meId, params.id)),
  );
  app.post('/api/settings', action(({ pool: db, meId, body }) => logic.updateSettings(db, meId, body)));
  app.post('/api/plan', action(({ pool: db, meId, body }) => logic.setPlan(db, meId, body)));
  app.post('/api/watch', action(({ pool: db, meId, body }) => logic.setOnWatch(db, meId, body)));
  app.post('/api/mode', action(({ pool: db, meId, body }) => logic.setMode(db, meId, body)));

  app.post('/api/circles', action(({ pool: db, meId, body }) => logic.createCircle(db, meId, body)));
  app.post('/api/circles/join', action(({ pool: db, meId, body }) => logic.joinCircleByCode(db, meId, body)));
  app.post(
    '/api/circles/:id/routing',
    action(({ pool: db, meId, body, params }) => logic.updateCircleRouting(db, meId, params.id, body)),
  );
  app.post(
    '/api/circles/:id/regenerate-code',
    action(({ pool: db, meId, params }) => logic.regenerateInviteCode(db, meId, params.id)),
  );
  app.post(
    '/api/circles/:id/leave',
    action(({ pool: db, meId, params }) => logic.leaveCircle(db, meId, params.id)),
  );
  app.post(
    '/api/circles/:id/members/:userId/role',
    action(({ pool: db, meId, body, params }) => logic.setMemberRole(db, meId, params.id, params.userId, body)),
  );
  app.post(
    '/api/circles/:id/members/:userId/admin',
    action(({ pool: db, meId, body, params }) => logic.setMemberAdmin(db, meId, params.id, params.userId, body)),
  );
  app.delete(
    '/api/circles/:id/members/:userId',
    action(({ pool: db, meId, params }) => logic.removeCircleMember(db, meId, params.id, params.userId)),
  );

  app.post('/api/sos', action(({ pool: db, meId, body }) => logic.triggerOwnSos(db, meId, body)));
  app.post(
    '/api/alerts/:id/respond',
    action(({ pool: db, meId, body, params }) => logic.setResponderStatus(db, meId, params.id, body)),
  );
  app.post(
    '/api/alerts/:id/messages',
    action(({ pool: db, meId, body, params }) => logic.sendSosMessage(db, meId, params.id, body)),
  );
  app.post(
    '/api/alerts/:id/resolve',
    action(({ pool: db, meId, params }) => logic.resolveAlert(db, meId, params.id)),
  );
  app.post(
    '/api/alerts/:id/silent',
    action(({ pool: db, meId, params }) => logic.toggleAlertSilent(db, meId, params.id)),
  );
  app.post(
    '/api/alerts/:id/nudge',
    action(({ pool: db, meId, params }) => logic.nudgeResponders(db, meId, params.id)),
  );

  app.post('/api/journeys', action(({ pool: db, meId, body }) => logic.startJourney(db, meId, body)));
  app.post(
    '/api/journeys/:id/checkin',
    action(({ pool: db, meId, params, body }) => logic.checkInJourney(db, meId, params.id, body)),
  );
  app.post(
    '/api/journeys/:id/arrive',
    action(({ pool: db, meId, params }) => logic.markJourneyArrived(db, meId, params.id)),
  );
  app.post(
    '/api/journeys/:id/cancel',
    action(({ pool: db, meId, params }) => logic.cancelJourney(db, meId, params.id)),
  );
  app.post(
    '/api/journeys/:id/nudge',
    action(({ pool: db, meId, params }) => logic.nudgeTraveler(db, meId, params.id)),
  );
  app.post(
    '/api/journeys/:id/miss',
    action(({ pool: db, meId, params }) => logic.simulateMissedCheckIn(db, meId, params.id)),
  );

  app.post(
    '/api/contacts/match',
    (req, res, next) => {
      if (rateLimiters && !rateLimiters.contactsMatch.hit(req.user.id)) {
        return next(new ApiError(429, 'Too many contact checks. Wait a few minutes and try again.'));
      }
      next();
    },
    action(({ pool: db, meId, body }) => logic.matchContacts(db, meId, body)),
  );
  app.post(
    '/api/contacts/invite',
    action(({ pool: db, meId, body }) => logic.inviteContact(db, meId, body)),
  );
  app.post(
    '/api/invites/:id/respond',
    action(({ pool: db, meId, body, params }) => logic.respondInvite(db, meId, params.id, body)),
  );

  app.post(
    '/api/notifications',
    action(({ pool: db, meId, body }) => logic.updateNotifications(db, meId, body)),
  );

  app.use('/api', (req, res) => {
    res.status(404).json({ ok: false, message: 'Not found.' });
  });

  // eslint-disable-next-line no-unused-vars
  app.use((err, req, res, next) => {
    if (res.headersSent) return next(err);
    if (err instanceof ApiError) return res.status(err.status).json({ ok: false, message: err.message });
    if (err?.type === 'entity.parse.failed') return res.status(400).json({ ok: false, message: 'Invalid JSON body.' });
    if (err?.code === '23505') return res.status(409).json({ ok: false, message: 'That already exists. Try again.' });
    if (err?.code === '22P02' || err?.code === '22021') {
      return res.status(400).json({ ok: false, message: 'That request is not valid.' });
    }
    logger.error?.('SisterSOS API error:', err?.message || err);
    res.status(500).json({ ok: false, message: 'Something went wrong on the server. Try again.' });
  });

  // --- HTTP + WebSocket server --------------------------------------------

  const server = http.createServer(app);
  const wss = new WebSocketServer({ noServer: true });

  server.on('upgrade', async (req, socket, head) => {
    try {
      const url = new URL(req.url || '/', 'http://localhost');
      if (url.pathname !== '/ws') {
        socket.destroy();
        return;
      }
      const token = url.searchParams.get('token') || '';
      const user = token ? await logic.getSessionUser(pool, hashToken(token)) : null;
      if (!user) {
        socket.write('HTTP/1.1 401 Unauthorized\r\nConnection: close\r\n\r\n');
        socket.destroy();
        return;
      }
      wss.handleUpgrade(req, socket, head, (ws) => {
        ws.userId = user.id;
        wss.emit('connection', ws, req);
      });
    } catch (error) {
      logger.error?.('WebSocket upgrade failed:', error?.message || error);
      socket.destroy();
    }
  });

  wss.on('connection', (ws) => {
    hub.add(ws.userId, ws);
    ws.isAlive = true;
    ws.on('pong', () => {
      ws.isAlive = true;
    });
    ws.on('message', (raw) => {
      try {
        const message = JSON.parse(String(raw));
        if (message?.type === 'ping') ws.send(JSON.stringify({ type: 'pong' }));
      } catch {
        // Ignore malformed client messages.
      }
    });
    ws.on('close', () => hub.remove(ws.userId, ws));
    ws.on('error', () => {});
    try {
      ws.send(JSON.stringify({ type: 'hello', serverTime: new Date().toISOString() }));
    } catch {
      // Ignore send errors on a closing socket.
    }
  });

  const heartbeat = setInterval(() => {
    for (const ws of wss.clients) {
      if (ws.isAlive === false) {
        ws.terminate();
        continue;
      }
      ws.isAlive = false;
      try {
        ws.ping();
      } catch {
        // Ignore ping errors.
      }
    }
  }, 25000);

  async function runDueJourneys() {
    try {
      const result = await logic.processDueJourneys(pool);
      if (result.notify.length) hub.notifyUsers(result.notify);
      return result;
    } catch (error) {
      logger.error?.('SisterSOS safety tick failed:', error?.message || error);
      return { notify: [], processed: 0 };
    }
  }

  let ticking = false;
  const timer = autoTick
    ? setInterval(async () => {
        if (ticking) return;
        ticking = true;
        try {
          await runDueJourneys();
        } finally {
          ticking = false;
        }
      }, tickMs)
    : null;

  async function close() {
    if (timer) clearInterval(timer);
    clearInterval(heartbeat);
    hub.closeAll();
    for (const ws of wss.clients) {
      try {
        ws.terminate();
      } catch {
        // Ignore terminate errors.
      }
    }
    await new Promise((resolve) => wss.close(() => resolve()));
    await new Promise((resolve) => {
      if (!server.listening) return resolve();
      server.close(() => resolve());
    });
  }

  return { app, server, wss, hub, close, runDueJourneys };
}
