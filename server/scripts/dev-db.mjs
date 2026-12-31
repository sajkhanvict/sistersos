// Local development helper: runs a temporary PostgreSQL 17 with the SisterSOS
// schema on port 54329 so you can try the API without a Neon account.
// Usage: npm run dev:db  (then DATABASE_URL=postgres://postgres:postgres@127.0.0.1:54329/sistersos)
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import EmbeddedPostgres from 'embedded-postgres';

import { createPool } from '../src/db.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const port = Number(process.env.LOCAL_DB_PORT || 54329);
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'sistersos-devdb-'));
const pg = new EmbeddedPostgres({
  databaseDir: dir,
  user: 'postgres',
  password: 'postgres',
  port,
  persistent: false,
  initdbFlags: ['--encoding=UTF8', '--locale=C'],
  onLog: () => {},
});

await pg.initialise();
await pg.start();
await pg.createDatabase('sistersos');
const url = `postgres://postgres:postgres@127.0.0.1:${port}/sistersos`;
const pool = createPool(url, { max: 1 });
await pool.query(fs.readFileSync(path.join(here, '..', 'sql', 'schema.sql'), 'utf8'));
await pool.end();
console.log(`Local Postgres is ready: ${url}`);
console.log('Keep this process running, then start the API with DATABASE_URL set to this value.');

async function stop() {
  try {
    await pg.stop();
  } catch {
    // Ignore stop errors.
  }
  try {
    fs.rmSync(dir, { recursive: true, force: true });
  } catch {
    // Ignore cleanup errors.
  }
  process.exit(0);
}

process.on('SIGINT', stop);
process.on('SIGTERM', stop);
setInterval(() => {}, 1 << 30);
