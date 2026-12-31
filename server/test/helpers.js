import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import EmbeddedPostgres from 'embedded-postgres';

import { createPool } from '../src/db.js';
import { createServer } from '../src/server.js';

const here = path.dirname(fileURLToPath(import.meta.url));

/** Starts a throwaway PostgreSQL 17, applies the schema and starts the API on a random port. */
export async function startTestEnv() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'sistersos-test-'));
  const port = 54341 + Math.floor(Math.random() * 180);
  const pg = new EmbeddedPostgres({
    databaseDir: dir,
    user: 'postgres',
    password: 'postgres',
    port,
    persistent: false,
    initdbFlags: ['--encoding=UTF8', '--locale=C'],
  });
  await pg.initialise();
  await pg.start();
  await pg.createDatabase('sistersos');
  const url = `postgres://postgres:postgres@127.0.0.1:${port}/sistersos`;
  const pool = createPool(url, { max: 6 });
  const schema = fs.readFileSync(path.join(here, '..', 'sql', 'schema.sql'), 'utf8');
  await pool.query(schema);
  const instance = createServer({
    pool,
    autoTick: false,
    logger: { error: (...args) => console.error('[api]', ...args) },
  });
  await new Promise((resolve) => instance.server.listen(0, '127.0.0.1', resolve));
  const baseUrl = `http://127.0.0.1:${instance.server.address().port}`;
  return {
    pg,
    pool,
    instance,
    baseUrl,
    wsUrl: `${baseUrl.replace('http', 'ws')}/ws`,
    async close() {
      await instance.close();
      await pool.end();
      try {
        await pg.stop();
      } catch {
        // The database may already be stopped.
      }
      try {
        fs.rmSync(dir, { recursive: true, force: true });
      } catch {
        // Ignore temp cleanup errors.
      }
    },
  };
}

/** Mirrors lib/services/contacts_service.dart and server phoneKey(). */
export function phoneHash(phone) {
  const digits = String(phone).replace(/\D/g, '');
  if (digits.length < 7) return null;
  return crypto.createHash('sha256').update(`sistersos:phone:${digits.slice(-9)}`).digest('hex');
}

export function apiClient(baseUrl) {
  let token = '';
  const call = async (method, route, body) => {
    const response = await fetch(baseUrl + route, {
      method,
      headers: {
        'Content-Type': 'application/json',
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    let json = {};
    try {
      json = await response.json();
    } catch {
      json = {};
    }
    return { status: response.status, ...json };
  };
  const client = {
    sync: null,
    get token() {
      return token;
    },
    set token(value) {
      token = value;
    },
    call,
    get: (route) => call('GET', route),
    post: (route, body = {}) => call('POST', route, body),
    del: (route) => call('DELETE', route),
    async signup(data) {
      const result = await call('POST', '/api/auth/signup', data);
      if (result.token) token = result.token;
      if (result.sync) client.sync = result.sync;
      return result;
    },
    async signin(email, password) {
      const result = await call('POST', '/api/auth/signin', { email, password });
      if (result.token) token = result.token;
      if (result.sync) client.sync = result.sync;
      return result;
    },
  };
  return client;
}

export function waitForWs(ws, predicate, timeoutMs = 4000) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      cleanup();
      reject(new Error('Timed out waiting for a WebSocket message'));
    }, timeoutMs);
    const onMessage = (raw) => {
      try {
        const message = JSON.parse(String(raw));
        if (predicate(message)) {
          cleanup();
          resolve(message);
        }
      } catch {
        // Ignore non-JSON frames.
      }
    };
    const onClose = (code) => {
      cleanup();
      reject(new Error(`WebSocket closed before the expected message (code ${code})`));
    };
    function cleanup() {
      clearTimeout(timer);
      ws.off('message', onMessage);
      ws.off('close', onClose);
    }
    ws.on('message', onMessage);
    ws.on('close', onClose);
  });
}
