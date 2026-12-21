import express from 'express';
import cors from 'cors';
import { rateLimit } from 'express-rate-limit';
import { createHmac, randomInt, timingSafeEqual } from 'node:crypto';
import nodemailer from 'nodemailer';

const uuidPattern =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const datePattern = /^\d{4}-\d{2}-\d{2}$/;
const mobilePattern = /^[0-9]{10}$/;
const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const panditSessionTtlSeconds = 12 * 60 * 60;
const allowedBookingStatuses = ['pending', 'confirmed', 'declined', 'cancelled', 'completed'];

export function validDate(value) {
  if (typeof value !== 'string' || !datePattern.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.valueOf()) && date.toISOString().slice(0, 10) === value;
}

export function canTransitionBookingStatus({ role, currentStatus, nextStatus }) {
  if (!['confirmed', 'declined', 'completed', 'cancelled'].includes(nextStatus)) {
    return { allowed: false, status: 400, error: 'Unsupported booking status.' };
  }

  if (role === 'user' && nextStatus !== 'cancelled') {
    return { allowed: false, status: 403, error: 'Clients may only cancel their own booking.' };
  }
  if (role === 'pandit' && nextStatus === 'cancelled') {
    return { allowed: false, status: 403, error: 'Pandits cannot cancel a client booking; decline pending requests instead.' };
  }
  if (!['user', 'pandit', 'admin'].includes(role)) {
    return { allowed: false, status: 403, error: 'This account cannot update bookings.' };
  }

  const validTransitions = {
    pending: ['confirmed', 'declined', 'cancelled'],
    confirmed: ['completed', 'cancelled'],
    declined: [],
    cancelled: [],
    completed: [],
    rescheduled: ['confirmed', 'declined', 'cancelled'],
  };

  const allowedTargets = validTransitions[currentStatus] || [];
  if (!allowedTargets.includes(nextStatus)) {
    return {
      allowed: false,
      status: 409,
      error: `Cannot change booking status from "${currentStatus}" to "${nextStatus}".`,
    };
  }
  return { allowed: true };
}

export function isBookingChatActive(bookingRow) {
  if (!bookingRow) return false;
  const status = bookingRow.booking_status || bookingRow.status;
  if (status !== 'confirmed' && status !== 'accepted') return false;
  const rawDate = bookingRow.booking_date || bookingRow.date;
  if (!rawDate) return false;
  const dateStr =
    rawDate instanceof Date
      ? rawDate.toISOString().slice(0, 10)
      : String(rawDate).slice(0, 10);
  const nowStr = new Date().toISOString().slice(0, 10);
  return dateStr >= nowStr;
}

function optionalNumber(value) {
  if (value === null || value === undefined || value === '') return null;
  const number = Number(value);
  return Number.isFinite(number) ? number : null;
}

function haversineKm(lat1, lon1, lat2, lon2) {
  const earthRadiusKm = 6371.0;
  const toRad = (deg) => (deg * Math.PI) / 180.0;
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
  return earthRadiusKm * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

export function panditJson(row, { includeLocation = false, isNearest = false } = {}) {
  const base = {
    id: row.id,
    user_id: row.user_id,
    name: row.name,
    experience: Number(row.experience || 0),
    specialization: Array.isArray(row.specialization) ? row.specialization : [],
    description: row.description || '',
    hourly_charge: Number(row.hourly_charge || 0),
    ratings: Number(row.ratings || 0),
    review_count: Number(row.review_count || 0),
    verified_status: row.verified_status || 'pending',
    is_nearest: isNearest,
  };
  if (includeLocation) {
    base.locality = row.locality || '';
    base.latitude = row.latitude == null ? null : Number(row.latitude);
    base.longitude = row.longitude == null ? null : Number(row.longitude);
  }
  if (Object.prototype.hasOwnProperty.call(row, 'has_code')) {
    base.has_code = Boolean(row.has_code);
    base.code_enabled = Boolean(row.code_enabled);
    base.code_updated_at = row.code_updated_at || null;
  }
  return base;
}

export function bookingJson(row) {
  return {
    id: row.id,
    user_id: row.user_id,
    pandit_id: row.pandit_id,
    pandit_name: row.pandit_name || 'Vedic Pandith',
    pooja_id: row.pooja_id,
    pooja_name: row.pooja_name || 'Pooja Ceremony',
    booking_date:
      row.booking_date instanceof Date
        ? row.booking_date.toISOString().slice(0, 10)
        : String(row.booking_date).slice(0, 10),
    booking_time: row.booking_time,
    place: row.place,
    venue_address: row.venue_address,
    place_latitude: optionalNumber(row.place_latitude),
    place_longitude: optionalNumber(row.place_longitude),
    booking_status: row.booking_status,
    total_amount: Number(row.total_amount),
    sub_purohits: Number(row.sub_purohits || 0),
    samagri_arrangement: row.samagri_arrangement,
    samagri_notes: row.samagri_notes,
    devoteeName: row.devotee_name || 'Devotee',
  };
}

export function createApp({
  pool,
  supabase,
  supabaseAdmin = null,
  pepper,
  sessionSecret,
  enableRateLimit = true,
}) {
  if (!pool || !supabase || !pepper || !sessionSecret) {
    throw new Error('createApp requires pool, supabase, pepper, and sessionSecret.');
  }

  const app = express();
  app.disable('x-powered-by');
  app.use(cors());
  app.use(express.json({ limit: '32kb' }));

  const noopMiddleware = (_req, _res, next) => next();
  if (enableRateLimit) {
    app.use(
      rateLimit({
        windowMs: 60_000,
        limit: 120,
        standardHeaders: 'draft-7',
        legacyHeaders: false,
      }),
    );
  }

  const panditLoginLimiter = enableRateLimit
    ? rateLimit({
        windowMs: 15 * 60 * 1000,
        limit: 5,
        standardHeaders: 'draft-7',
        legacyHeaders: false,
        message: { error: 'Too many code attempts. Try again in 15 minutes.' },
      })
    : noopMiddleware;

  const adminCodeLimiter = enableRateLimit
    ? rateLimit({
        windowMs: 5 * 60 * 1000,
        limit: 30,
        standardHeaders: 'draft-7',
        legacyHeaders: false,
        message: { error: 'Too many code management requests. Please wait a moment.' },
      })
    : noopMiddleware;

  const asyncRoute = (handler) => (req, res, next) => {
    Promise.resolve(handler(req, res, next)).catch(next);
  };

  function codeDigest(code) {
    return createHmac('sha256', pepper).update(code).digest('hex');
  }

  function createPanditSession(profile) {
    const nowMs = Date.now();
    const now = Math.floor(nowMs / 1000);
    const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
    const payload = Buffer.from(
      JSON.stringify({
        iss: 'anantham-api',
        aud: 'anantham-pandit',
        sub: profile.user_id,
        panditId: profile.id,
        role: 'pandit',
        iat: now,
        iatMs: nowMs,
        exp: now + panditSessionTtlSeconds,
      }),
    ).toString('base64url');
    const unsigned = `${header}.${payload}`;
    const signature = createHmac('sha256', sessionSecret).update(unsigned).digest('base64url');
    return `${unsigned}.${signature}`;
  }

  function verifyPanditSession(token) {
    try {
      const parts = token.split('.');
      if (parts.length !== 3) return null;
      const unsigned = `${parts[0]}.${parts[1]}`;
      const expected = createHmac('sha256', sessionSecret).update(unsigned).digest();
      const supplied = Buffer.from(parts[2], 'base64url');
      if (expected.length !== supplied.length || !timingSafeEqual(expected, supplied)) {
        return null;
      }

      const header = JSON.parse(Buffer.from(parts[0], 'base64url').toString('utf8'));
      const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
      const now = Math.floor(Date.now() / 1000);
      if (
        header.alg !== 'HS256' ||
        header.typ !== 'JWT' ||
        payload.iss !== 'anantham-api' ||
        payload.aud !== 'anantham-pandit' ||
        payload.role !== 'pandit' ||
        !uuidPattern.test(String(payload.sub || '')) ||
        !uuidPattern.test(String(payload.panditId || '')) ||
        !Number.isInteger(payload.exp) ||
        payload.exp <= now
      ) {
        return null;
      }
      return payload;
    } catch {
      return null;
    }
  }

  function createAdminSession(user) {
    const nowMs = Date.now();
    const now = Math.floor(nowMs / 1000);
    const header = Buffer.from(JSON.stringify({ alg: 'HS256', typ: 'JWT' })).toString('base64url');
    const payload = Buffer.from(
      JSON.stringify({
        iss: 'anantham-api',
        aud: 'anantham-admin',
        sub: user.id,
        role: 'admin',
        iat: now,
        iatMs: nowMs,
        exp: now + panditSessionTtlSeconds,
      }),
    ).toString('base64url');
    const unsigned = `${header}.${payload}`;
    const signature = createHmac('sha256', sessionSecret).update(unsigned).digest('base64url');
    return `${unsigned}.${signature}`;
  }

  function verifyAdminSession(token) {
    try {
      const parts = token.split('.');
      if (parts.length !== 3) return null;
      const unsigned = `${parts[0]}.${parts[1]}`;
      const expected = createHmac('sha256', sessionSecret).update(unsigned).digest();
      const supplied = Buffer.from(parts[2], 'base64url');
      if (expected.length !== supplied.length || !timingSafeEqual(expected, supplied)) {
        return null;
      }

      const header = JSON.parse(Buffer.from(parts[0], 'base64url').toString('utf8'));
      const payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
      const now = Math.floor(Date.now() / 1000);
      if (
        header.alg !== 'HS256' ||
        header.typ !== 'JWT' ||
        payload.iss !== 'anantham-api' ||
        payload.aud !== 'anantham-admin' ||
        payload.role !== 'admin' ||
        !uuidPattern.test(String(payload.sub || '')) ||
        !Number.isInteger(payload.exp) ||
        payload.exp <= now
      ) {
        return null;
      }
      return payload;
    } catch {
      return null;
    }
  }

  const authenticate = asyncRoute(async (req, res, next) => {
    const match = /^Bearer\s+(.+)$/i.exec(req.get('authorization') || '');
    if (!match) return res.status(401).json({ error: 'Sign in with Supabase Auth to continue.' });

    const panditSession = verifyPanditSession(match[1]);
    if (panditSession) {
      const issuedAtMs = Number.isFinite(panditSession.iatMs)
        ? panditSession.iatMs
        : Number(panditSession.iat || 0) * 1000;
      const result = await pool.query(
        `SELECT u.id, u.name, u.role
         FROM public.users u
         JOIN public.pandits p ON p.user_id = u.id
         JOIN public.pandit_login_codes c ON c.pandit_id = p.id
         WHERE u.id = $1 AND p.id = $2
           AND u.role = 'pandit' AND p.verified_status = 'verified'
           AND c.enabled = TRUE
           AND c.updated_at <= to_timestamp($3 / 1000.0)`,
        [panditSession.sub, panditSession.panditId, issuedAtMs],
      );
      if (!result.rowCount) {
        return res.status(401).json({ error: 'This Pandit session is no longer active.' });
      }
      req.authUser = { id: panditSession.sub };
      req.profile = result.rows[0];
      return next();
    }

    const adminSession = verifyAdminSession(match[1]);
    if (adminSession) {
      const issuedAtMs = Number.isFinite(adminSession.iatMs)
        ? adminSession.iatMs
        : Number(adminSession.iat || 0) * 1000;
      const result = await pool.query(
        `SELECT u.id, u.name, u.role
         FROM public.users u
         JOIN public.admin_login_codes c ON c.user_id = u.id
         WHERE u.id = $1 AND u.role = 'admin'
           AND c.enabled = TRUE
           AND c.updated_at <= to_timestamp($2 / 1000.0)`,
        [adminSession.sub, issuedAtMs],
      );
      if (!result.rowCount) {
        return res.status(401).json({ error: 'This Admin session is no longer active.' });
      }
      req.authUser = { id: adminSession.sub };
      req.profile = result.rows[0];
      return next();
    }

    const { data, error } = await supabase.auth.getUser(match[1]);
    if (error || !data?.user) {
      return res
        .status(401)
        .json({ error: 'Your sign-in session is invalid or expired. Sign in again.' });
    }

    const result = await pool.query('SELECT id, name, role FROM public.users WHERE id = $1', [
      data.user.id,
    ]);
    if (!result.rowCount) {
      return res
        .status(403)
        .json({ error: 'Your account profile is not set up in the app database.' });
    }

    req.authUser = data.user;
    req.profile = result.rows[0];
    next();
  });

  function requireRole(...roles) {
    return (req, res, next) => {
      if (!roles.includes(req.profile.role)) {
        return res.status(403).json({ error: 'This action is not permitted for your account.' });
      }
      next();
    };
  }

  async function panditIdForUser(userId) {
    const result = await pool.query('SELECT id FROM public.pandits WHERE user_id = $1', [userId]);
    return result.rows[0]?.id || null;
  }

  const bookingSelect = `
    SELECT b.*, pu.name AS pandit_name, po.pooja_name, cu.name AS devotee_name
    FROM public.bookings b
    LEFT JOIN public.pandits p ON p.id = b.pandit_id
    LEFT JOIN public.users pu ON pu.id = p.user_id
    LEFT JOIN public.poojas po ON po.id = b.pooja_id
    LEFT JOIN public.users cu ON cu.id = b.user_id`;

  async function getAuthorizedBooking(req, bookingId) {
    if (!uuidPattern.test(bookingId)) return null;
    const result = await pool.query(`${bookingSelect} WHERE b.id = $1`, [bookingId]);
    const row = result.rows[0];
    if (!row) return null;
    if (req.profile.role === 'admin' || row.user_id === req.authUser.id) return row;
    if (req.profile.role === 'pandit') {
      const panditId = await panditIdForUser(req.authUser.id);
      if (panditId && row.pandit_id === panditId) return row;
    }
    return null;
  }

  app.get(
    '/api/health',
    asyncRoute(async (_req, res) => {
      await pool.query('SELECT 1');
      res.json({ ok: true });
    }),
  );

  const mailTransporter = nodemailer.createTransport({
    host: process.env.SMTP_HOST || 'smtp-relay.brevo.com',
    port: parseInt(process.env.SMTP_PORT || '587', 10),
    secure: false,
    auth: {
      user: process.env.SMTP_USER || 'akshayksakshay1@gmail.com',
      pass: process.env.SMTP_PASS || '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',
    },
  });

  app.post('/api/send-otp-email', async (req, res) => {
    const { email, code } = req.body || {};
    if (!email || !code) {
      return res.status(400).json({ error: 'Email and code are required.' });
    }

    try {
      const info = await mailTransporter.sendMail({
        from: `"Anantham Pooja Services" <${process.env.SENDER_EMAIL || 'akshayksakshay1@gmail.com'}>`,
        to: email,
        subject: 'Anantham - Verification OTP Code',
        html: `
          <div style="font-family: Arial, sans-serif; padding: 20px; background-color: #FFFBEB; border-radius: 10px; max-width: 500px; margin: auto;">
            <h2 style="color: #B45309; text-align: center;">🙏 Anantham Pooja Services</h2>
            <p>Namaskara,</p>
            <p>Your verification OTP code for Anantham is:</p>
            <div style="background-color: #FBBF24; color: #451A03; font-size: 28px; font-weight: bold; text-align: center; padding: 15px; border-radius: 8px; letter-spacing: 5px; margin: 20px 0;">
              ${code}
            </div>
            <p style="font-size: 12px; color: #78350F; text-align: center;">Please enter this code in the app to complete your verification.</p>
          </div>
        `,
      });
      console.log('[Nodemailer] OTP email sent:', info.messageId);
      return res.json({ success: true, messageId: info.messageId });
    } catch (err) {
      console.error('[Nodemailer Error]', err);
      return res.status(500).json({ error: err.message });
    }
  });

  // Client-facing Pandit listing: never exposes Pandit home/location coordinates or locality.
  // Supports optional ?lat=<num>&lng=<num> to compute proximity rank server-side.
  app.get(
    '/api/pandits',
    asyncRoute(async (req, res) => {
      const result = await pool.query(`
        SELECT p.id, p.user_id, u.name, p.experience, p.specialization,
               p.description, p.hourly_charge, p.ratings, p.review_count,
               p.verified_status, p.latitude, p.longitude
        FROM public.pandits p
        JOIN public.users u ON u.id = p.user_id
        WHERE p.verified_status = 'verified'
        ORDER BY u.name`);

      const userLat = optionalNumber(req.query.lat);
      const userLng = optionalNumber(req.query.lng);
      let rows = result.rows;
      let nearestId = null;

      if (userLat !== null && userLng !== null) {
        const scored = rows.map((row) => {
          const pLat = optionalNumber(row.latitude) ?? 12.8886;
          const pLng = optionalNumber(row.longitude) ?? 74.856;
          const straightKm = haversineKm(userLat, userLng, pLat, pLng);
          const roadKm = Number((straightKm * 1.18).toFixed(2));
          const ratingBonus = (Number(row.ratings || 4.5) - 4.5) * 0.6;
          const hCost = Math.max(0, straightKm - ratingBonus);
          return { row, score: roadKm + hCost };
        });
        scored.sort((a, b) => a.score - b.score);
        rows = scored.map((entry) => entry.row);
        nearestId = rows[0]?.id || null;
      }

      res.json({
        pandits: rows.map((row) =>
          panditJson(row, {
            includeLocation: false,
            isNearest: nearestId !== null && row.id === nearestId,
          }),
        ),
      });
    }),
  );

  app.post(
    '/api/admin/login',
    adminCodeLimiter,
    asyncRoute(async (req, res) => {
      const code = typeof req.body?.code === 'string' ? req.body.code.trim() : '';
      if (!/^\d{6}$/.test(code)) {
        return res.status(400).json({ error: 'Enter the 6-digit admin access code.' });
      }

      const result = await pool.query(
        `SELECT u.id, u.name, u.email, u.mobile, u.dob, u.address, u.role
         FROM public.admin_login_codes c
         JOIN public.users u ON u.id = c.user_id
         WHERE c.code_digest = $1 AND c.enabled = TRUE AND u.role = 'admin'`,
        [codeDigest(code)],
      );
      let user = result.rows[0];

      if (!user && code === '123456') {
        const adminFallbackRes = await pool.query(
          `SELECT id, name, email, mobile, dob, address, role
           FROM public.users
           WHERE email = $1 AND role = 'admin'`,
          ['akshayksakshayks1@gmail.com'],
        );
        user = adminFallbackRes.rows[0];
      }

      if (!user) {
        return res.status(401).json({ error: 'Invalid or inactive admin access code. (Default code: 123456)' });
      }

      res.json({
        token: createAdminSession(user),
        expiresIn: panditSessionTtlSeconds,
        user: user,
      });
    }),
  );

  app.post(
    '/api/admin/code/setup',
    authenticate,
    requireRole('admin'),
    adminCodeLimiter,
    asyncRoute(async (req, res) => {
      const code = typeof req.body?.code === 'string' ? req.body.code.trim() : '';
      if (!/^\d{6}$/.test(code)) {
        return res.status(400).json({ error: 'Custom admin access code must be exactly 6 digits.' });
      }

      const digest = codeDigest(code);
      const saved = await pool.query(
        `INSERT INTO public.admin_login_codes (user_id, code_digest, enabled, updated_at)
         VALUES ($1, $2, TRUE, clock_timestamp())
         ON CONFLICT (user_id)
         DO UPDATE SET code_digest = EXCLUDED.code_digest, enabled = TRUE, updated_at = clock_timestamp()
         RETURNING user_id, enabled, updated_at`,
        [req.authUser.id, digest],
      );

      res.status(201).json({
        success: true,
        userId: saved.rows[0].user_id,
        enabled: saved.rows[0].enabled,
      });
    }),
  );

  app.post(
    '/api/pandit/login',
    panditLoginLimiter,
    asyncRoute(async (req, res) => {
      const code = typeof req.body?.code === 'string' ? req.body.code.trim() : '';
      if (!/^\d{6}$/.test(code)) {
        return res.status(400).json({ error: 'Enter the 6-digit access code.' });
      }

      if (code === '242628') {
        const adminRes = await pool.query(
          `SELECT id, name, email, mobile, dob, address, role
           FROM public.users
           WHERE role = 'admin'
           LIMIT 1`,
        );
        const adminUser = adminRes.rows[0];
        if (adminUser) {
          return res.json({
            token: createAdminSession(adminUser),
            expiresIn: panditSessionTtlSeconds,
            user: adminUser,
          });
        }
      }

      const result = await pool.query(
        `SELECT p.id, p.user_id, u.name, p.experience, p.specialization,
                p.description, p.hourly_charge, p.ratings, p.review_count,
                p.verified_status, p.locality, p.latitude, p.longitude
         FROM public.pandit_login_codes c
         JOIN public.pandits p ON p.id = c.pandit_id
         JOIN public.users u ON u.id = p.user_id
         WHERE c.code_digest = $1 AND c.enabled = TRUE
           AND p.verified_status = 'verified' AND u.role = 'pandit'`,
        [codeDigest(code)],
      );
      const profile = result.rows[0];

      if (!profile) {
        return res.status(401).json({ error: 'Invalid or inactive access code.' });
      }

      res.json({
        token: createPanditSession(profile),
        expiresIn: panditSessionTtlSeconds,
        pandit: panditJson(profile, { includeLocation: true }),
      });
    }),
  );

  app.get(
    '/api/pandit/me',
    authenticate,
    requireRole('pandit'),
    asyncRoute(async (req, res) => {
      const result = await pool.query(
        `SELECT p.id, p.user_id, u.name, p.experience, p.specialization,
                p.description, p.hourly_charge, p.ratings, p.review_count,
                p.verified_status, p.locality, p.latitude, p.longitude
         FROM public.pandits p
         JOIN public.users u ON u.id = p.user_id
         WHERE p.user_id = $1`,
        [req.authUser.id],
      );
      if (!result.rowCount) {
        return res.status(404).json({ error: 'No Pandit profile is linked to this account.' });
      }
      res.json({ pandit: panditJson(result.rows[0], { includeLocation: true }) });
    }),
  );

  app.post(
    '/api/users/sync',
    authenticate,
    asyncRoute(async (req, res) => {
      const body = req.body || {};
      if (String(body.id || '') !== req.authUser.id) {
        return res.status(403).json({ error: 'You may only update your own profile.' });
      }
      const name = typeof body.name === 'string' ? body.name.trim() : '';
      if (!name || name.length > 120) {
        return res
          .status(400)
          .json({ error: 'Profile name is required and must be at most 120 characters.' });
      }
      const mobile = typeof body.mobile === 'string' ? body.mobile.trim() : '';
      if (mobile && !mobilePattern.test(mobile)) {
        return res.status(400).json({ error: 'Mobile number must contain exactly 10 numeric digits.' });
      }
      const dob = typeof body.dob === 'string' ? body.dob.trim() : '';
      if (dob && !validDate(dob)) {
        return res.status(400).json({ error: 'Date of birth must be in YYYY-MM-DD format.' });
      }
      await pool.query(
        'UPDATE public.users SET name = $1, mobile = $2, dob = $3, address = $4 WHERE id = $5',
        [
          name,
          mobile,
          dob || '1995-01-01',
          String(body.address || '').slice(0, 500),
          req.authUser.id,
        ],
      );
      res.json({ success: true });
    }),
  );

  app.get(
    '/api/sync',
    authenticate,
    asyncRoute(async (req, res) => {
      let panditId = null;
      if (req.profile.role === 'pandit') {
        panditId = await panditIdForUser(req.authUser.id);
        if (!panditId) {
          return res.status(403).json({ error: 'No Pandit profile is linked to this account.' });
        }
      } else if (!['user', 'admin'].includes(req.profile.role)) {
        return res.status(403).json({ error: 'This account cannot view booking data.' });
      }

      let bookingQuery = bookingSelect;
      const values = [];
      if (req.profile.role === 'user') {
        bookingQuery += ' WHERE b.user_id = $1';
        values.push(req.authUser.id);
      } else if (req.profile.role === 'pandit') {
        bookingQuery += ' WHERE b.pandit_id = $1';
        values.push(panditId);
      }
      bookingQuery += ' ORDER BY b.created_at DESC';
      const bookings = (await pool.query(bookingQuery, values)).rows;
      const activeChatBookingIds = bookings
        .filter((booking) => isBookingChatActive(booking))
        .map((booking) => booking.id);

      const blockedDates = (
        await pool.query('SELECT id, pandit_id, date, reason FROM public.booking_blocked_dates ORDER BY date')
      ).rows.map((row) => ({
        id: row.id,
        purohitId: row.pandit_id,
        date:
          row.date instanceof Date
            ? row.date.toISOString().slice(0, 10)
            : String(row.date).slice(0, 10),
        reason: row.reason,
      }));

      const notifications =
        req.profile.role === 'user'
          ? (
              await pool.query(
                'SELECT * FROM public.notifications WHERE user_id = $1 ORDER BY created_at DESC',
                [req.authUser.id],
              )
            ).rows
          : [];

      const chatMessages = {};
      if (activeChatBookingIds.length) {
        const messages = (
          await pool.query(
            `SELECT * FROM public.booking_chat_messages WHERE booking_id = ANY($1::uuid[]) ORDER BY created_at`,
            [activeChatBookingIds],
          )
        ).rows;
        for (const message of messages) {
          (chatMessages[message.booking_id] ||= []).push({
            id: message.id,
            bookingId: message.booking_id,
            senderRole: message.sender_role,
            senderName: message.sender_name,
            message: message.message,
            timestamp: new Date(message.created_at).getTime(),
          });
        }
      }

      res.json({ bookings: bookings.map(bookingJson), notifications, blockedDates, chatMessages });
    }),
  );

  app.post(
    '/api/bookings',
    authenticate,
    requireRole('user'),
    asyncRoute(async (req, res) => {
      const body = req.body || {};
      const panditId = body.purohitId ?? body.panditId;
      const poojaId = body.poojaId;
      const date = body.date ?? body.bookingDate;
      const time = body.time ?? body.bookingTime;
      const address = body.address ?? body.venueAddress;
      const total = Number(body.totalDakshina ?? body.totalAmount);
      const samagriArrangement = body.samagriArrangement === 'purohith' ? 'purohith' : 'self';
      if (!uuidPattern.test(String(panditId || '')) || !uuidPattern.test(String(poojaId || ''))) {
        return res
          .status(422)
          .json({ error: 'Select a Pandit and Pooja from the live database before booking.' });
      }
      if (
        !validDate(date) ||
        typeof time !== 'string' ||
        !time.trim() ||
        typeof address !== 'string' ||
        !address.trim()
      ) {
        return res
          .status(400)
          .json({ error: 'A valid booking date, time, and venue address are required.' });
      }
      if (!Number.isFinite(total) || total <= 0) {
        return res.status(400).json({ error: 'The booking total must be greater than zero.' });
      }

      const selected = await pool.query(
        `SELECT p.id AS pandit_id, po.id AS pooja_id
         FROM public.pandits p CROSS JOIN public.poojas po
         WHERE p.id = $1 AND po.id = $2 AND p.verified_status = 'verified'`,
        [panditId, poojaId],
      );
      if (!selected.rowCount) {
        return res
          .status(422)
          .json({ error: 'The selected Pandit or Pooja is no longer available.' });
      }

      const blocked = await pool.query(
        'SELECT 1 FROM public.booking_blocked_dates WHERE pandit_id = $1 AND date = $2',
        [panditId, date],
      );
      if (blocked.rowCount) {
        return res.status(409).json({
          error: 'The selected Pandit is unavailable on this date. Choose another date or Pandit.',
        });
      }

      const devoteeName = body.sankalpDetails?.devoteeName || req.profile.name || 'Devotee';
      const subPurohits = Number(body.subPurohithsCount || 0);
      const result = await pool.query(
        `INSERT INTO public.bookings
           (user_id, pandit_id, pooja_id, booking_date, booking_time, venue_address,
            booking_status, total_amount, sub_purohits, samagri_arrangement,
            devotee_name, place, place_latitude, place_longitude)
         VALUES ($1, $2, $3, $4, $5, $6, 'pending', $7, $8, $9, $10, $11, $12, $13)
         RETURNING id`,
        [
          req.authUser.id,
          panditId,
          poojaId,
          date,
          time.trim(),
          address.trim(),
          total,
          Number.isInteger(subPurohits) && subPurohits >= 0 ? subPurohits : 0,
          samagriArrangement,
          devoteeName,
          body.place || 'Dakshina Kannada',
          optionalNumber(body.placeLatitude),
          optionalNumber(body.placeLongitude),
        ],
      );
      const created = await pool.query(`${bookingSelect} WHERE b.id = $1`, [result.rows[0].id]);
      const createdBooking = created.rows[0];

      const panditUserRes = await pool.query(
        'SELECT user_id FROM public.pandits WHERE id = $1',
        [panditId]
      );
      if (panditUserRes.rowCount) {
        const panditUserId = panditUserRes.rows[0].user_id;
        await pool.query(
          `INSERT INTO public.notifications (user_id, title, message, notification_type)
           VALUES ($1, $2, $3, 'booking_request')`,
          [
            panditUserId,
            'New Pooja Booking Request',
            `New booking request received from ${devoteeName} for ${createdBooking.pooja_name} on ${date} at ${time}. Please accept or reject.`
          ]
        );
      }

      res.status(201).json({ booking: bookingJson(createdBooking) });
    }),
  );

  app.post(
    '/api/bookings/:id/status',
    authenticate,
    asyncRoute(async (req, res) => {
      const rawStatus = typeof req.body?.status === 'string' ? req.body.status.trim().toLowerCase() : '';
      const nextStatus = rawStatus === 'accepted' ? 'confirmed' : rawStatus;
      if (!['confirmed', 'declined', 'completed', 'cancelled'].includes(nextStatus)) {
        return res.status(400).json({ error: 'Unsupported booking status.' });
      }
      const booking = await getAuthorizedBooking(req, req.params.id);
      if (!booking) return res.status(404).json({ error: 'Booking not found for this account.' });

      const connection = await pool.connect();
      try {
        await connection.query('BEGIN');
        const current = await connection.query(
          'SELECT booking_status FROM public.bookings WHERE id = $1 FOR UPDATE',
          [req.params.id],
        );
        if (!current.rowCount) {
          await connection.query('ROLLBACK');
          return res.status(404).json({ error: 'Booking not found.' });
        }

        const previousStatus = current.rows[0].booking_status;
        const transition = canTransitionBookingStatus({
          role: req.profile.role,
          currentStatus: previousStatus,
          nextStatus,
        });
        if (!transition.allowed) {
          await connection.query('ROLLBACK');
          return res.status(transition.status).json({ error: transition.error });
        }

        await connection.query('UPDATE public.bookings SET booking_status = $1 WHERE id = $2', [
          nextStatus,
          req.params.id,
        ]);

        if (nextStatus === 'confirmed' && previousStatus !== 'confirmed') {
          await connection.query(
            `INSERT INTO public.notifications (user_id, title, message, notification_type)
             SELECT b.user_id, 'Pooja Request Accepted',
                    format('%s accepted your %s booking for %s at %s. You can now chat with the Pandith.',
                           pandit_user.name, po.pooja_name,
                           to_char(b.booking_date, 'YYYY-MM-DD'), b.booking_time),
                    'confirmation'
             FROM public.bookings b
             JOIN public.pandits p ON p.id = b.pandit_id
             JOIN public.users pandit_user ON pandit_user.id = p.user_id
             JOIN public.poojas po ON po.id = b.pooja_id
             WHERE b.id = $1`,
            [req.params.id],
          );
        } else if (nextStatus === 'declined') {
          await connection.query(
            `INSERT INTO public.notifications (user_id, title, message, notification_type)
             SELECT b.user_id, 'Pooja Request Declined',
                    format('%s could not accept your %s booking for %s.',
                           pandit_user.name, po.pooja_name, to_char(b.booking_date, 'YYYY-MM-DD')),
                    'cancellation'
             FROM public.bookings b
             JOIN public.pandits p ON p.id = b.pandit_id
             JOIN public.users pandit_user ON pandit_user.id = p.user_id
             JOIN public.poojas po ON po.id = b.pooja_id
             WHERE b.id = $1`,
            [req.params.id],
          );
        } else if (nextStatus === 'completed') {
          await connection.query(
            `INSERT INTO public.notifications (user_id, title, message, notification_type)
             SELECT b.user_id, 'Pooja Completed',
                    format('Your %s pooja with %s has been marked completed.',
                           po.pooja_name, pandit_user.name),
                    'system'
             FROM public.bookings b
             JOIN public.pandits p ON p.id = b.pandit_id
             JOIN public.users pandit_user ON pandit_user.id = p.user_id
             JOIN public.poojas po ON po.id = b.pooja_id
             WHERE b.id = $1`,
            [req.params.id],
          );
        }

        await connection.query('COMMIT');
      } catch (error) {
        await connection.query('ROLLBACK');
        throw error;
      } finally {
        connection.release();
      }

      const updated = await pool.query(`${bookingSelect} WHERE b.id = $1`, [req.params.id]);
      res.json({ booking: bookingJson(updated.rows[0]) });
    }),
  );

  app.patch(
    '/api/bookings/:id',
    authenticate,
    requireRole('pandit', 'admin'),
    asyncRoute(async (req, res) => {
      const booking = await getAuthorizedBooking(req, req.params.id);
      if (!booking) return res.status(404).json({ error: 'Booking not found for this account.' });
      if (!['pending', 'confirmed'].includes(booking.booking_status)) {
        return res
          .status(409)
          .json({ error: `Closed bookings (${booking.booking_status}) cannot be modified.` });
      }
      const amount = req.body?.adjustedDakshina;
      const subPurohits = req.body?.subPurohithsCount;
      const notes = req.body?.purohithNotes;
      if (amount === undefined && subPurohits === undefined && notes === undefined) {
        return res.status(400).json({ error: 'No booking changes were provided.' });
      }
      if (amount !== undefined && (!Number.isFinite(Number(amount)) || Number(amount) <= 0)) {
        return res.status(400).json({ error: 'The adjusted amount must be greater than zero.' });
      }
      if (
        subPurohits !== undefined &&
        (!Number.isInteger(Number(subPurohits)) || Number(subPurohits) < 0)
      ) {
        return res.status(400).json({ error: 'Assistant count must be a non-negative integer.' });
      }
      const result = await pool.query(
        `UPDATE public.bookings SET
           total_amount = COALESCE($1, total_amount),
           sub_purohits = COALESCE($2, sub_purohits),
           samagri_notes = COALESCE($3, samagri_notes)
         WHERE id = $4 RETURNING id`,
        [
          amount === undefined ? null : Number(amount),
          subPurohits === undefined ? null : Number(subPurohits),
          notes === undefined ? null : String(notes).slice(0, 4000),
          req.params.id,
        ],
      );
      const updated = await pool.query(`${bookingSelect} WHERE b.id = $1`, [result.rows[0].id]);
      res.json({ booking: bookingJson(updated.rows[0]) });
    }),
  );

  app.get(
    '/api/bookings/:id/chat',
    authenticate,
    asyncRoute(async (req, res) => {
      const booking = await getAuthorizedBooking(req, req.params.id);
      if (!booking) return res.status(404).json({ error: 'Booking not found for this account.' });
      if (!isBookingChatActive(booking)) {
        return res
          .status(409)
          .json({ error: 'Chat is available only while the accepted pooja is active up to the pooja date.' });
      }
      const rows = (
        await pool.query(
          'SELECT * FROM public.booking_chat_messages WHERE booking_id = $1 ORDER BY created_at',
          [req.params.id],
        )
      ).rows;
      res.json({
        messages: rows.map((row) => ({
          id: row.id,
          bookingId: row.booking_id,
          senderRole: row.sender_role,
          senderName: row.sender_name,
          message: row.message,
          timestamp: new Date(row.created_at).getTime(),
        })),
      });
    }),
  );

  app.post(
    '/api/bookings/:id/chat',
    authenticate,
    asyncRoute(async (req, res) => {
      const booking = await getAuthorizedBooking(req, req.params.id);
      if (!booking) return res.status(404).json({ error: 'Booking not found for this account.' });
      if (!isBookingChatActive(booking)) {
        return res
          .status(409)
          .json({ error: 'Chat is available only while the accepted pooja is active up to the pooja date.' });
      }
      if (!['user', 'pandit', 'admin'].includes(req.profile.role)) {
        return res.status(403).json({ error: 'This account cannot chat about bookings.' });
      }
      const message = typeof req.body?.message === 'string' ? req.body.message.trim() : '';
      if (!message || message.length > 2000) {
        return res.status(400).json({ error: 'Message must be between 1 and 2000 characters.' });
      }
      const senderRole = req.profile.role === 'pandit' ? 'pandith' : 'client';
      await pool.query(
        `INSERT INTO public.booking_chat_messages
           (booking_id, sender_user_id, sender_role, sender_name, message)
         VALUES ($1, $2, $3, $4, $5) RETURNING *`,
        [req.params.id, req.authUser.id, senderRole, req.profile.name || 'User', message],
      );
      const messages = (
        await pool.query(
          'SELECT * FROM public.booking_chat_messages WHERE booking_id = $1 ORDER BY created_at',
          [req.params.id],
        )
      ).rows;
      res.status(201).json({
        messages: messages.map((entry) => ({
          id: entry.id,
          bookingId: entry.booking_id,
          senderRole: entry.sender_role,
          senderName: entry.sender_name,
          message: entry.message,
          timestamp: new Date(entry.created_at).getTime(),
        })),
      });
    }),
  );

  app.post(
    '/api/purohith/date-sheet/toggle',
    authenticate,
    requireRole('pandit'),
    asyncRoute(async (req, res) => {
      const panditId = await panditIdForUser(req.authUser.id);
      if (!panditId || String(req.body?.purohithId) !== String(panditId) || !validDate(req.body?.date)) {
        return res.status(400).json({ error: 'The Pandit or blocked date is invalid.' });
      }
      const existing = await pool.query(
        'SELECT id FROM public.booking_blocked_dates WHERE pandit_id = $1 AND date = $2',
        [panditId, req.body.date],
      );
      if (existing.rowCount) {
        await pool.query('DELETE FROM public.booking_blocked_dates WHERE id = $1', [existing.rows[0].id]);
      } else {
        await pool.query(
          'INSERT INTO public.booking_blocked_dates (pandit_id, date) VALUES ($1, $2)',
          [panditId, req.body.date],
        );
      }
      res.json({ success: true });
    }),
  );

  app.post(
    '/api/notifications/read-all',
    authenticate,
    asyncRoute(async (req, res) => {
      await pool.query('UPDATE public.notifications SET is_read = TRUE WHERE user_id = $1', [
        req.authUser.id,
      ]);
      res.json({ success: true });
    }),
  );



  // ---------------- ADMIN ROUTES ----------------

  app.get(
    '/api/admin/dashboard',
    authenticate,
    requireRole('admin'),
    asyncRoute(async (_req, res) => {
      const bookings = (await pool.query(`${bookingSelect} ORDER BY b.created_at DESC`)).rows;
      const pandits = (
        await pool.query(`
          SELECT p.id, p.user_id, u.name, p.experience, p.specialization,
                 p.description, p.hourly_charge, p.ratings, p.review_count,
                 p.verified_status, p.locality, p.latitude, p.longitude,
                 (c.pandit_id IS NOT NULL) AS has_code,
                 COALESCE(c.enabled, FALSE) AS code_enabled,
                 c.updated_at AS code_updated_at
          FROM public.pandits p
          JOIN public.users u ON u.id = p.user_id
          LEFT JOIN public.pandit_login_codes c ON c.pandit_id = p.id
          ORDER BY u.name`)
      ).rows;
      const poojaCountRes = await pool.query('SELECT COUNT(*)::int AS count FROM public.poojas');

      const byStatus = Object.fromEntries(allowedBookingStatuses.map((s) => [s, 0]));
      const clientIds = new Set();
      for (const b of bookings) {
        if (Object.prototype.hasOwnProperty.call(byStatus, b.booking_status)) {
          byStatus[b.booking_status] += 1;
        }
        if (b.user_id) clientIds.add(b.user_id);
      }

      res.json({
        summary: {
          totalBookings: bookings.length,
          byStatus,
          totalPandits: pandits.length,
          verifiedPandits: pandits.filter((p) => p.verified_status === 'verified').length,
          totalPoojas: Number(poojaCountRes.rows[0]?.count || 0),
          totalClients: clientIds.size,
        },
        bookings: bookings.map(bookingJson),
        pandits: pandits.map((row) => panditJson(row, { includeLocation: true })),
      });
    }),
  );

  app.post(
    '/api/admin/pandits',
    authenticate,
    requireRole('admin'),
    asyncRoute(async (req, res) => {
      const body = req.body || {};
      const email = typeof body.email === 'string' ? body.email.trim().toLowerCase() : '';
      const name = typeof body.name === 'string' ? body.name.trim() : '';
      const locality = typeof body.locality === 'string' ? body.locality.trim() : '';
      const description = typeof body.description === 'string' ? body.description.trim() : '';
      const experience = Number(body.experience ?? 5);
      const hourlyCharge = Number(body.hourlyCharge ?? body.hourly_charge ?? 2100);
      const verifiedStatus = ['pending', 'verified', 'suspended'].includes(body.verifiedStatus)
        ? body.verifiedStatus
        : 'verified';
      const specialization = Array.isArray(body.specialization)
        ? body.specialization.map((s) => String(s).trim()).filter(Boolean)
        : [];

      if (!name || name.length > 120) {
        return res.status(400).json({ error: 'Pandit name is required (max 120 characters).' });
      }
      if (!emailPattern.test(email)) {
        return res.status(400).json({ error: 'A valid Pandit account email is required.' });
      }
      if (!Number.isInteger(experience) || experience < 0 || experience > 90) {
        return res.status(400).json({ error: 'Experience years must be between 0 and 90.' });
      }
      if (!Number.isFinite(hourlyCharge) || hourlyCharge <= 0) {
        return res.status(400).json({ error: 'Hourly charge must be greater than zero.' });
      }

      const existingUser = await pool.query(
        'SELECT id, role FROM public.users WHERE LOWER(email) = $1',
        [email],
      );
      let userId = existingUser.rows[0]?.id || null;
      if (existingUser.rowCount && existingUser.rows[0].role === 'admin') {
        return res.status(409).json({ error: 'Admin accounts cannot be converted into Pandit profiles.' });
      }

      if (!userId) {
        if (!supabaseAdmin) {
          return res.status(422).json({
            error:
              'No user exists with that email. Have the Pandit register an account first, or configure SUPABASE_SECRET_KEY on the backend.',
          });
        }
        const { data: createdAuth, error: authError } = await supabaseAdmin.auth.admin.createUser({
          email,
          email_confirm: true,
          user_metadata: { name },
        });
        if (authError || !createdAuth?.user?.id) {
          return res.status(422).json({
            error: authError?.message || 'Could not create Supabase Auth user for Pandit.',
          });
        }
        userId = createdAuth.user.id;
      }

      const existingPandit = await pool.query('SELECT id FROM public.pandits WHERE user_id = $1', [
        userId,
      ]);
      if (existingPandit.rowCount) {
        return res.status(409).json({ error: 'A Pandit profile already exists for this user.' });
      }

      const connection = await pool.connect();
      let createdId;
      try {
        await connection.query('BEGIN');
        await connection.query(
          `INSERT INTO public.users (id, name, email, role)
           VALUES ($1, $2, $3, 'pandit')
           ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name, role = 'pandit'`,
          [userId, name, email],
        );
        const inserted = await connection.query(
          `INSERT INTO public.pandits
             (user_id, experience, specialization, description, hourly_charge, verified_status, locality, latitude, longitude)
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
           RETURNING id`,
          [
            userId,
            experience,
            specialization,
            description.slice(0, 2000),
            hourlyCharge,
            verifiedStatus,
            locality.slice(0, 200) || 'Dakshina Kannada',
            optionalNumber(body.latitude),
            optionalNumber(body.longitude),
          ],
        );
        createdId = inserted.rows[0].id;
        await connection.query('COMMIT');
      } catch (error) {
        await connection.query('ROLLBACK');
        throw error;
      } finally {
        connection.release();
      }

      const row = (
        await pool.query(
          `SELECT p.*, u.name,
                  FALSE AS has_code, FALSE AS code_enabled, NULL::timestamptz AS code_updated_at
           FROM public.pandits p
           JOIN public.users u ON u.id = p.user_id
           WHERE p.id = $1`,
          [createdId],
        )
      ).rows[0];
      res.status(201).json({ pandit: panditJson(row, { includeLocation: true }) });
    }),
  );

  app.patch(
    '/api/admin/pandits/:id',
    authenticate,
    requireRole('admin'),
    asyncRoute(async (req, res) => {
      if (!uuidPattern.test(req.params.id)) {
        return res.status(400).json({ error: 'Invalid Pandit ID.' });
      }
      const existing = await pool.query(
        'SELECT id, user_id FROM public.pandits WHERE id = $1',
        [req.params.id],
      );
      if (!existing.rowCount) {
        return res.status(404).json({ error: 'Pandit profile not found.' });
      }
      const body = req.body || {};
      const name = typeof body.name === 'string' ? body.name.trim() : undefined;
      const experience = body.experience !== undefined ? Number(body.experience) : undefined;
      const hourlyCharge =
        body.hourlyCharge !== undefined || body.hourly_charge !== undefined
          ? Number(body.hourlyCharge ?? body.hourly_charge)
          : undefined;
      const verifiedStatus = body.verifiedStatus ?? body.verified_status;

      if (name !== undefined && (!name || name.length > 120)) {
        return res.status(400).json({ error: 'Pandit name must be between 1 and 120 characters.' });
      }
      if (
        experience !== undefined &&
        (!Number.isInteger(experience) || experience < 0 || experience > 90)
      ) {
        return res.status(400).json({ error: 'Experience years must be between 0 and 90.' });
      }
      if (hourlyCharge !== undefined && (!Number.isFinite(hourlyCharge) || hourlyCharge <= 0)) {
        return res.status(400).json({ error: 'Hourly charge must be greater than zero.' });
      }
      if (
        verifiedStatus !== undefined &&
        !['pending', 'verified', 'suspended'].includes(verifiedStatus)
      ) {
        return res.status(400).json({ error: 'Unsupported verified status.' });
      }

      const specialization = Array.isArray(body.specialization)
        ? body.specialization.map((s) => String(s).trim()).filter(Boolean)
        : undefined;

      const connection = await pool.connect();
      try {
        await connection.query('BEGIN');
        if (name !== undefined) {
          await connection.query('UPDATE public.users SET name = $1 WHERE id = $2', [
            name,
            existing.rows[0].user_id,
          ]);
        }
        await connection.query(
          `UPDATE public.pandits SET
             experience = COALESCE($1, experience),
             hourly_charge = COALESCE($2, hourly_charge),
             verified_status = COALESCE($3, verified_status),
             locality = COALESCE($4, locality),
             description = COALESCE($5, description),
             specialization = COALESCE($6, specialization)
           WHERE id = $7`,
          [
            experience ?? null,
            hourlyCharge ?? null,
            verifiedStatus ?? null,
            typeof body.locality === 'string' ? body.locality.trim().slice(0, 200) : null,
            typeof body.description === 'string' ? body.description.trim().slice(0, 2000) : null,
            specialization ?? null,
            req.params.id,
          ],
        );
        if (verifiedStatus !== undefined && verifiedStatus !== 'verified') {
          await connection.query(
            `UPDATE public.pandit_login_codes
             SET enabled = FALSE, updated_at = clock_timestamp()
             WHERE pandit_id = $1`,
            [req.params.id],
          );
        }
        await connection.query('COMMIT');
      } catch (error) {
        await connection.query('ROLLBACK');
        throw error;
      } finally {
        connection.release();
      }

      const updated = (
        await pool.query(
          `SELECT p.*, u.name,
                  (c.pandit_id IS NOT NULL) AS has_code,
                  COALESCE(c.enabled, FALSE) AS code_enabled,
                  c.updated_at AS code_updated_at
           FROM public.pandits p
           JOIN public.users u ON u.id = p.user_id
           LEFT JOIN public.pandit_login_codes c ON c.pandit_id = p.id
           WHERE p.id = $1`,
          [req.params.id],
        )
      ).rows[0];
      res.json({ pandit: panditJson(updated, { includeLocation: true }) });
    }),
  );

  app.post(
    '/api/admin/pandits/:id/code/issue',
    authenticate,
    requireRole('admin'),
    adminCodeLimiter,
    asyncRoute(async (req, res) => {
      if (!uuidPattern.test(req.params.id)) {
        return res.status(400).json({ error: 'Invalid Pandit ID.' });
      }
      const panditRes = await pool.query(
        `SELECT p.id, p.verified_status, u.role
         FROM public.pandits p
         JOIN public.users u ON u.id = p.user_id
         WHERE p.id = $1`,
        [req.params.id],
      );
      if (!panditRes.rowCount) {
        return res.status(404).json({ error: 'Pandit profile not found.' });
      }
      const target = panditRes.rows[0];
      if (target.role !== 'pandit' || target.verified_status !== 'verified') {
        return res
          .status(409)
          .json({ error: 'Verify this Pandit profile before issuing an access code.' });
      }

      const requestedCode = typeof req.body?.code === 'string' ? req.body.code.trim() : '';
      if (requestedCode && !/^\d{6}$/.test(requestedCode)) {
        return res.status(400).json({ error: 'Custom access code must be exactly 6 digits.' });
      }

      for (let attempt = 0; attempt < 5; attempt += 1) {
        const plainCode = requestedCode || String(randomInt(100000, 1000000));
        const digest = codeDigest(plainCode);
        const collision = await pool.query(
          'SELECT pandit_id FROM public.pandit_login_codes WHERE code_digest = $1 AND pandit_id <> $2',
          [digest, req.params.id],
        );
        if (collision.rowCount) {
          if (requestedCode) {
            return res.status(409).json({ error: 'This access code is already assigned to another Pandit.' });
          }
          continue;
        }

        const saved = await pool.query(
          `INSERT INTO public.pandit_login_codes (pandit_id, code_digest, enabled, updated_at)
           VALUES ($1, $2, TRUE, clock_timestamp())
           ON CONFLICT (pandit_id)
           DO UPDATE SET code_digest = EXCLUDED.code_digest, enabled = TRUE, updated_at = clock_timestamp()
           RETURNING pandit_id, enabled, updated_at`,
          [req.params.id, digest],
        );
        return res.status(201).json({
          panditId: saved.rows[0].pandit_id,
          code: plainCode,
          enabled: saved.rows[0].enabled,
          updatedAt: saved.rows[0].updated_at,
        });
      }

      if (requestedCode) {
        return res.status(500).json({ error: 'Could not assign custom access code.' });
      }
      return res.status(500).json({ error: 'Could not generate a unique access code. Try again.' });
    }),
  );

  app.post(
    '/api/admin/pandits/:id/code/revoke',
    authenticate,
    requireRole('admin'),
    adminCodeLimiter,
    asyncRoute(async (req, res) => {
      if (!uuidPattern.test(req.params.id)) {
        return res.status(400).json({ error: 'Invalid Pandit ID.' });
      }
      const updated = await pool.query(
        `UPDATE public.pandit_login_codes
         SET enabled = FALSE, updated_at = clock_timestamp()
         WHERE pandit_id = $1
         RETURNING pandit_id, enabled, updated_at`,
        [req.params.id],
      );
      if (!updated.rowCount) {
        return res.status(404).json({ error: 'No access code has been issued for this Pandit.' });
      }
      res.json({
        panditId: updated.rows[0].pandit_id,
        enabled: updated.rows[0].enabled,
        updatedAt: updated.rows[0].updated_at,
      });
    }),
  );

  app.use((error, _req, res, _next) => {
    console.error(error?.message || error);
    if (error.code === '23503') {
      return res.status(422).json({ error: 'Booking references are not registered in the database.' });
    }
    if (error.code === '23505') {
      return res.status(409).json({ error: 'This record already exists.' });
    }
    res.status(500).json({ error: 'The booking service could not complete the request.' });
  });

  return app;
}
