import 'dotenv/config';
import pg from 'pg';
import { createClient } from '@supabase/supabase-js';
import { createApp } from './app.js';

const { Pool } = pg;

const supabasePublicKey = process.env.SUPABASE_PUBLISHABLE_KEY || process.env.SUPABASE_ANON_KEY;
const supabaseSecretKey =
  process.env.SUPABASE_SECRET_KEY || process.env.SUPABASE_SERVICE_ROLE_KEY || null;

const requiredEnv = [
  ['DATABASE_URL', process.env.DATABASE_URL],
  ['SUPABASE_URL', process.env.SUPABASE_URL],
  ['SUPABASE_PUBLISHABLE_KEY or SUPABASE_ANON_KEY', supabasePublicKey],
  ['PANDIT_ACCESS_CODE_PEPPER', process.env.PANDIT_ACCESS_CODE_PEPPER],
  ['PANDIT_SESSION_SECRET', process.env.PANDIT_SESSION_SECRET],
];
const missingEnv = requiredEnv.filter(([, value]) => !value).map(([name]) => name);
if (missingEnv.length) {
  throw new Error(`Missing required backend environment variables: ${missingEnv.join(', ')}`);
}

const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
  ssl: process.env.DATABASE_SSL === 'false' ? false : { rejectUnauthorized: true },
  max: 10,
  idleTimeoutMillis: 30000,
  connectionTimeoutMillis: 10000,
});

const supabase = createClient(process.env.SUPABASE_URL, supabasePublicKey, {
  auth: { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
});

const supabaseAdmin = supabaseSecretKey
  ? createClient(process.env.SUPABASE_URL, supabaseSecretKey, {
      auth: { autoRefreshToken: false, persistSession: false, detectSessionInUrl: false },
    })
  : null;

const app = createApp({
  pool,
  supabase,
  supabaseAdmin,
  pepper: process.env.PANDIT_ACCESS_CODE_PEPPER,
  sessionSecret: process.env.PANDIT_SESSION_SECRET,
});

const port = Number(process.env.PORT || 3000);
const server = app.listen(port, () => console.log(`Anantham Booking API listening on ${port}`));

async function shutdown() {
  server.close();
  await pool.end();
  process.exit(0);
}
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
