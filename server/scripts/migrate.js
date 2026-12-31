import 'dotenv/config';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import { createPool } from '../src/db.js';

const here = path.dirname(fileURLToPath(import.meta.url));
const connectionString = process.env.DATABASE_URL;
if (!connectionString) {
  console.error('DATABASE_URL is missing. Copy server/.env.example to server/.env and paste your Neon connection string.');
  process.exit(1);
}

const schema = fs.readFileSync(path.join(here, '..', 'sql', 'schema.sql'), 'utf8');
const pool = createPool(connectionString, { max: 1 });
try {
  await pool.query(schema);
  console.log('SisterSOS schema is up to date.');
} catch (error) {
  console.error('Migration failed:', error.message);
  process.exitCode = 1;
} finally {
  await pool.end();
}
