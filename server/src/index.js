import 'dotenv/config';

import { createPool } from './db.js';
import { createServer } from './server.js';

const connectionString = process.env.DATABASE_URL;
if (!connectionString) {
  console.error(
    'DATABASE_URL is missing. Copy server/.env.example to server/.env and paste your Neon connection string.',
  );
  process.exit(1);
}

// Some shells and tools export PORT=0 ("pick any free port"). Treat a missing
// or invalid PORT as the default so `npm start` always uses 8787.
const requestedPort = Number(process.env.PORT);
const port =
  Number.isInteger(requestedPort) && requestedPort > 0 && requestedPort < 65536 ? requestedPort : 8787;
// Local runs stay on loopback. Hosted platforms set NODE_ENV=production (or
// HOST=0.0.0.0), so the server listens on all interfaces and passes health checks.
const host = process.env.HOST || (process.env.NODE_ENV === 'production' ? '0.0.0.0' : '127.0.0.1');

const pool = createPool(connectionString);
pool.on('error', (error) => {
  console.error('Postgres pool error:', error.message);
});

const instance = createServer({ pool });

instance.server.listen(port, host, () => {
  console.log(`SisterSOS API is live on http://${host}:${port}`);
  console.log('Live sync: ws://' + host + ':' + port + '/ws');
});

let shuttingDown = false;
async function shutdown(signal) {
  if (shuttingDown) return;
  shuttingDown = true;
  console.log(`\n${signal} received. Closing SisterSOS API…`);
  try {
    await instance.close();
    await pool.end();
  } catch (error) {
    console.error('Shutdown error:', error.message);
  }
  process.exit(0);
}

process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));
