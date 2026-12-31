import pg from 'pg';

const { Pool } = pg;

/**
 * Builds a node-postgres config from a Neon (or local) connection string.
 * Neon requires TLS. `channel_binding` is stripped because node-postgres does
 * not use it.
 */
export function poolConfig(connectionString) {
  const url = new URL(connectionString);
  const sslmode = (url.searchParams.get('sslmode') || '').toLowerCase();
  url.searchParams.delete('sslmode');
  url.searchParams.delete('channel_binding');
  const needsSsl =
    sslmode === 'require' ||
    sslmode === 'verify-ca' ||
    sslmode === 'verify-full' ||
    /\.neon\.tech$/i.test(url.hostname);
  const config = { connectionString: url.toString() };
  if (needsSsl) {
    config.ssl = { rejectUnauthorized: sslmode === 'verify-ca' || sslmode === 'verify-full' };
  }
  return config;
}

export function createPool(connectionString, options = {}) {
  return new Pool({
    ...poolConfig(connectionString),
    max: Number(process.env.PG_POOL_MAX || 8),
    idleTimeoutMillis: 30000,
    connectionTimeoutMillis: 15000,
    ...options,
  });
}
