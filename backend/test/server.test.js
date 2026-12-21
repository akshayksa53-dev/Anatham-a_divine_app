import { describe, it, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { createApp, canTransitionBookingStatus } from '../src/app.js';

const PEPPER = 'test-pepper-secret-value-123456';
const SESSION_SECRET = 'test-session-secret-value-654321';

const IDS = {
  client1: '11111111-1111-4111-8111-111111111111',
  client2: '22222222-2222-4222-8222-222222222222',
  admin: '33333333-3333-4333-8333-333333333333',
  panditUser1: '44444444-4444-4444-8444-444444444444',
  panditUser2: '55555555-5555-4555-8555-555555555555',
  pandit1: '66666666-6666-4666-8666-666666666666',
  pandit2: '77777777-7777-4777-8777-777777777777',
  pooja1: '88888888-8888-4888-8888-888888888888',
  booking1: '99999999-9999-4999-8999-999999999999',
  booking2: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
};

function createMockDb() {
  const state = {
    users: new Map([
      [IDS.client1, { id: IDS.client1, name: 'Devotee One', email: 'client1@example.com', role: 'user' }],
      [IDS.client2, { id: IDS.client2, name: 'Devotee Two', email: 'client2@example.com', role: 'user' }],
      [IDS.admin, { id: IDS.admin, name: 'Admin User', email: 'admin@example.com', role: 'admin' }],
      [IDS.panditUser1, { id: IDS.panditUser1, name: 'Sri Raghavendra Bhat', email: 'p1@example.com', role: 'pandit' }],
      [IDS.panditUser2, { id: IDS.panditUser2, name: 'Sri Madhava Rao', email: 'p2@example.com', role: 'pandit' }],
    ]),
    pandits: new Map([
      [
        IDS.pandit1,
        {
          id: IDS.pandit1,
          user_id: IDS.panditUser1,
          experience: 18,
          specialization: ['Ganapathi Homa'],
          description: 'Senior Archaka',
          hourly_charge: 2500,
          ratings: 4.9,
          review_count: 50,
          verified_status: 'verified',
          locality: 'Kadri, Mangaluru',
          latitude: 12.8886,
          longitude: 74.856,
        },
      ],
      [
        IDS.pandit2,
        {
          id: IDS.pandit2,
          user_id: IDS.panditUser2,
          experience: 10,
          specialization: ['Satyanarayana'],
          description: 'Vedic Pandit',
          hourly_charge: 2100,
          ratings: 4.7,
          review_count: 20,
          verified_status: 'verified',
          locality: 'Puttur, Dakshina Kannada',
          latitude: 12.7596,
          longitude: 75.2071,
        },
      ],
    ]),
    poojas: new Map([[IDS.pooja1, { id: IDS.pooja1, pooja_name: 'Ganapathi Homa' }]]),
    codes: new Map(),
    adminCodes: new Map(),
    bookings: new Map([
      [
        IDS.booking1,
        {
          id: IDS.booking1,
          user_id: IDS.client1,
          pandit_id: IDS.pandit1,
          pooja_id: IDS.pooja1,
          booking_date: '2026-12-20',
          booking_time: '08:30 AM',
          venue_address: 'Kadri Temple Road, Mangaluru',
          booking_status: 'pending',
          total_amount: 2500,
          sub_purohits: 0,
          samagri_arrangement: 'self',
          samagri_notes: null,
          devotee_name: 'Devotee One',
          place: 'Kadri, Mangaluru',
          place_latitude: 12.8886,
          place_longitude: 74.856,
          created_at: new Date(),
        },
      ],
    ]),
    blockedDates: [],
    notifications: [],
    chatMessages: [],
  };

  function enrichBooking(b) {
    const pandit = state.pandits.get(b.pandit_id);
    const panditUser = pandit ? state.users.get(pandit.user_id) : null;
    const pooja = state.poojas.get(b.pooja_id);
    const clientUser = state.users.get(b.user_id);
    return {
      ...b,
      pandit_name: panditUser?.name || 'Vedic Pandith',
      pooja_name: pooja?.pooja_name || 'Pooja Ceremony',
      devotee_name: clientUser?.name || b.devotee_name,
    };
  }

  async function query(sql, params = []) {
    const s = sql.replace(/\s+/g, ' ').trim();

    if (s === 'BEGIN' || s === 'COMMIT' || s === 'ROLLBACK' || s === 'SELECT 1') {
      return { rowCount: 1, rows: [{ '?column?': 1 }] };
    }
    if (s.startsWith('SELECT id, name, role FROM public.users WHERE id = $1')) {
      const u = state.users.get(params[0]);
      return { rowCount: u ? 1 : 0, rows: u ? [u] : [] };
    }
    if (s.startsWith('SELECT id FROM public.pandits WHERE user_id = $1')) {
      const p = [...state.pandits.values()].find((x) => x.user_id === params[0]);
      return { rowCount: p ? 1 : 0, rows: p ? [{ id: p.id }] : [] };
    }
    if (s.includes('FROM public.pandits p JOIN public.users u ON u.id = p.user_id WHERE p.verified_status')) {
      const rows = [...state.pandits.values()]
        .filter((p) => p.verified_status === 'verified')
        .map((p) => ({ ...p, name: state.users.get(p.user_id)?.name }));
      return { rowCount: rows.length, rows };
    }
    if (s.includes('FROM public.users WHERE role = \'admin\'')) {
      const u = [...state.users.values()].find((x) => x.role === 'admin');
      return { rowCount: u ? 1 : 0, rows: u ? [u] : [] };
    }
    if (s.includes('FROM public.pandit_login_codes c JOIN public.pandits p')) {
      const [digest] = params;
      for (const codeRow of state.codes.values()) {
        if (codeRow.code_digest === digest && codeRow.enabled) {
          const p = state.pandits.get(codeRow.pandit_id);
          const u = p ? state.users.get(p.user_id) : null;
          if (p && u && p.verified_status === 'verified' && u.role === 'pandit') {
            return { rowCount: 1, rows: [{ ...p, name: u.name }] };
          }
        }
      }
      return { rowCount: 0, rows: [] };
    }
    if (s.includes('FROM public.admin_login_codes c JOIN public.users u')) {
      const [digest] = params;
      for (const codeRow of state.adminCodes.values()) {
        if (codeRow.code_digest === digest && codeRow.enabled) {
          const u = state.users.get(codeRow.user_id);
          if (u && u.role === 'admin') {
            return { rowCount: 1, rows: [u] };
          }
        }
      }
      return { rowCount: 0, rows: [] };
    }
    if (s.includes('JOIN public.admin_login_codes c ON c.user_id = u.id WHERE u.id = $1')) {
      const [userId, issuedAtMs] = params;
      const u = state.users.get(userId);
      const c = state.adminCodes.get(userId);
      if (u && c && u.role === 'admin' && c.enabled && c.updated_at.getTime() <= issuedAtMs) {
        return { rowCount: 1, rows: [u] };
      }
      return { rowCount: 0, rows: [] };
    }
    if (s.startsWith('INSERT INTO public.admin_login_codes')) {
      const [userId, digest] = params;
      const row = {
        user_id: userId,
        code_digest: digest,
        enabled: true,
        updated_at: new Date(),
      };
      state.adminCodes.set(userId, row);
      return { rowCount: 1, rows: [row] };
    }
    if (s.includes('JOIN public.pandit_login_codes c ON c.pandit_id = p.id WHERE u.id = $1')) {
      const [userId, panditId, issuedAtMs] = params;
      const u = state.users.get(userId);
      const p = state.pandits.get(panditId);
      const c = state.codes.get(panditId);
      if (
        u &&
        p &&
        c &&
        p.user_id === u.id &&
        u.role === 'pandit' &&
        p.verified_status === 'verified' &&
        c.enabled &&
        c.updated_at.getTime() <= issuedAtMs
      ) {
        return { rowCount: 1, rows: [u] };
      }
      return { rowCount: 0, rows: [] };
    }
    if (s.includes('SELECT p.id, p.verified_status, u.role FROM public.pandits p')) {
      const p = state.pandits.get(params[0]);
      const u = p ? state.users.get(p.user_id) : null;
      return {
        rowCount: p && u ? 1 : 0,
        rows: p && u ? [{ id: p.id, verified_status: p.verified_status, role: u.role }] : [],
      };
    }
    if (s.startsWith('SELECT pandit_id FROM public.pandit_login_codes WHERE code_digest = $1')) {
      const [digest, selfId] = params;
      const hit = [...state.codes.values()].find(
        (c) => c.code_digest === digest && c.pandit_id !== selfId,
      );
      return { rowCount: hit ? 1 : 0, rows: hit ? [{ pandit_id: hit.pandit_id }] : [] };
    }
    if (s.startsWith('INSERT INTO public.pandit_login_codes')) {
      const [panditId, digest] = params;
      const row = {
        pandit_id: panditId,
        code_digest: digest,
        enabled: true,
        updated_at: new Date(),
      };
      state.codes.set(panditId, row);
      return { rowCount: 1, rows: [row] };
    }
    if (s.startsWith('UPDATE public.pandit_login_codes SET enabled = FALSE')) {
      const [panditId] = params;
      const existing = state.codes.get(panditId);
      if (!existing) return { rowCount: 0, rows: [] };
      existing.enabled = false;
      existing.updated_at = new Date();
      return { rowCount: 1, rows: [existing] };
    }
    if (s.includes('LEFT JOIN public.pandit_login_codes c ON c.pandit_id = p.id ORDER BY u.name')) {
      const rows = [...state.pandits.values()].map((p) => {
        const u = state.users.get(p.user_id);
        const c = state.codes.get(p.id);
        return {
          ...p,
          name: u?.name,
          has_code: Boolean(c),
          code_enabled: Boolean(c?.enabled),
          code_updated_at: c?.updated_at || null,
        };
      });
      return { rowCount: rows.length, rows };
    }
    if (s.startsWith('SELECT COUNT(*)::int AS count FROM public.poojas')) {
      return { rowCount: 1, rows: [{ count: state.poojas.size }] };
    }
    if (s.includes('FROM public.bookings b') && s.includes('WHERE b.id = $1')) {
      const b = state.bookings.get(params[0]);
      return { rowCount: b ? 1 : 0, rows: b ? [enrichBooking(b)] : [] };
    }
    if (s.includes('FROM public.bookings b') && s.includes('ORDER BY b.created_at DESC')) {
      let rows = [...state.bookings.values()];
      if (s.includes('WHERE b.user_id = $1')) {
        rows = rows.filter((b) => b.user_id === params[0]);
      } else if (s.includes('WHERE b.pandit_id = $1')) {
        rows = rows.filter((b) => b.pandit_id === params[0]);
      }
      return { rowCount: rows.length, rows: rows.map(enrichBooking) };
    }
    if (s.startsWith('SELECT booking_status FROM public.bookings WHERE id = $1 FOR UPDATE')) {
      const b = state.bookings.get(params[0]);
      return { rowCount: b ? 1 : 0, rows: b ? [{ booking_status: b.booking_status }] : [] };
    }
    if (s.startsWith('UPDATE public.bookings SET booking_status = $1 WHERE id = $2')) {
      const [status, id] = params;
      const b = state.bookings.get(id);
      if (b) b.booking_status = status;
      return { rowCount: b ? 1 : 0, rows: [] };
    }
    if (s.startsWith('INSERT INTO public.notifications')) {
      state.notifications.push({ id: `n-${state.notifications.length + 1}`, booking_id: params[0] });
      return { rowCount: 1, rows: [] };
    }
    if (s.startsWith('SELECT id, pandit_id, date, reason FROM public.booking_blocked_dates')) {
      return { rowCount: state.blockedDates.length, rows: state.blockedDates };
    }
    if (s.startsWith('SELECT * FROM public.notifications WHERE user_id = $1')) {
      return { rowCount: 0, rows: [] };
    }
    if (s.startsWith('SELECT * FROM public.booking_chat_messages WHERE booking_id = ANY')) {
      const ids = new Set(params[0]);
      const rows = state.chatMessages.filter((m) => ids.has(m.booking_id));
      return { rowCount: rows.length, rows };
    }
    if (s.startsWith('SELECT * FROM public.booking_chat_messages WHERE booking_id = $1')) {
      const rows = state.chatMessages.filter((m) => m.booking_id === params[0]);
      return { rowCount: rows.length, rows };
    }
    if (s.startsWith('INSERT INTO public.booking_chat_messages')) {
      const [booking_id, sender_user_id, sender_role, sender_name, message] = params;
      const msg = {
        id: `msg-${state.chatMessages.length + 1}`,
        booking_id,
        sender_user_id,
        sender_role,
        sender_name,
        message,
        created_at: new Date(),
      };
      state.chatMessages.push(msg);
      return { rowCount: 1, rows: [msg] };
    }
    if (s.startsWith('UPDATE public.pandits SET') || s.startsWith('UPDATE public.users SET')) {
      return { rowCount: 1, rows: [] };
    }

    throw new Error(`Unhandled mock SQL: ${s}`);
  }

  return {
    state,
    pool: {
      query,
      connect: async () => ({ query, release: () => {} }),
    },
  };
}

function createMockSupabase() {
  const tokenMap = {
    'token-client-1': { id: IDS.client1 },
    'token-client-2': { id: IDS.client2 },
    'token-admin': { id: IDS.admin },
    'token-pandit-1': { id: IDS.panditUser1 },
  };
  return {
    auth: {
      getUser: async (token) => {
        const user = tokenMap[token];
        return user ? { data: { user }, error: null } : { data: { user: null }, error: new Error('Invalid') };
      },
    },
  };
}

describe('Anantham Booking API', () => {
  let server;
  let baseUrl;
  let db;

  beforeEach(async () => {
    db = createMockDb();
    const app = createApp({
      pool: db.pool,
      supabase: createMockSupabase(),
      pepper: PEPPER,
      sessionSecret: SESSION_SECRET,
      enableRateLimit: false,
    });
    await new Promise((resolve) => {
      server = app.listen(0, '127.0.0.1', () => {
        const addr = server.address();
        baseUrl = `http://127.0.0.1:${addr.port}`;
        resolve();
      });
    });
  });

  afterEach(async () => {
    if (server) {
      await new Promise((resolve) => server.close(resolve));
    }
  });

  async function api(path, { method = 'GET', token, body } = {}) {
    const res = await fetch(`${baseUrl}${path}`, {
      method,
      headers: {
        ...(body ? { 'Content-Type': 'application/json' } : {}),
        ...(token ? { Authorization: `Bearer ${token}` } : {}),
      },
      body: body ? JSON.stringify(body) : undefined,
    });
    return { status: res.status, json: await res.json() };
  }

  it('omits Pandit home/location details from public /api/pandits while ranking by query coords', async () => {
    const res = await api('/api/pandits?lat=12.76&lng=75.20');
    assert.equal(res.status, 200);
    assert.equal(res.json.pandits.length, 2);
    assert.equal(res.json.pandits[0].id, IDS.pandit2);
    assert.equal(res.json.pandits[0].is_nearest, true);
    for (const pandit of res.json.pandits) {
      assert.equal('locality' in pandit, false);
      assert.equal('latitude' in pandit, false);
      assert.equal('longitude' in pandit, false);
    }
  });

  it('verifies admin role on the backend for all admin routes', async () => {
    const unauth = await api('/api/admin/dashboard');
    assert.equal(unauth.status, 401);

    const clientAttempt = await api('/api/admin/dashboard', { token: 'token-client-1' });
    assert.equal(clientAttempt.status, 403);

    const issueAttempt = await api(`/api/admin/pandits/${IDS.pandit1}/code/issue`, {
      method: 'POST',
      token: 'token-client-1',
    });
    assert.equal(issueAttempt.status, 403);

    const adminDashboard = await api('/api/admin/dashboard', { token: 'token-admin' });
    assert.equal(adminDashboard.status, 200);
    assert.equal(adminDashboard.json.summary.totalBookings, 1);
    assert.equal(adminDashboard.json.summary.byStatus.pending, 1);
  });

  it('issues, rotates, and revokes Pandit 6-digit codes securely with keyed digest and session invalidation', async () => {
    const issued = await api(`/api/admin/pandits/${IDS.pandit1}/code/issue`, {
      method: 'POST',
      token: 'token-admin',
    });
    assert.equal(issued.status, 201);
    assert.match(issued.json.code, /^\d{6}$/);

    // Stored only as HMAC digest, never plaintext
    const storedRecord = db.state.codes.get(IDS.pandit1);
    assert.equal(
      storedRecord.code_digest,
      createHmac('sha256', PEPPER).update(issued.json.code).digest('hex'),
    );
    assert.notEqual(storedRecord.code_digest, issued.json.code);

    // Dashboard never exposes plaintext code or digest
    const dash = await api('/api/admin/dashboard', { token: 'token-admin' });
    const panditEntry = dash.json.pandits.find((p) => p.id === IDS.pandit1);
    assert.equal(panditEntry.has_code, true);
    assert.equal(panditEntry.code_enabled, true);
    assert.equal('code' in panditEntry, false);
    assert.equal('code_digest' in panditEntry, false);

    // Pandit signs in with issued code
    const login = await api('/api/pandit/login', {
      method: 'POST',
      body: { code: issued.json.code },
    });
    assert.equal(login.status, 200);
    const panditToken = login.json.token;

    // Wait 5ms so clock_timestamp advances past iatMs on rotation
    await new Promise((r) => setTimeout(r, 5));

    // Rotate code: old code and old session stop working
    const rotated = await api(`/api/admin/pandits/${IDS.pandit1}/code/issue`, {
      method: 'POST',
      token: 'token-admin',
    });
    assert.equal(rotated.status, 201);
    assert.match(rotated.json.code, /^\d{6}$/);

    const oldSessionAfterRotate = await api('/api/pandit/me', { token: panditToken });
    assert.equal(oldSessionAfterRotate.status, 401);

    const oldCodeLogin = await api('/api/pandit/login', {
      method: 'POST',
      body: { code: issued.json.code },
    });
    assert.equal(oldCodeLogin.status, 401);

    // Revoke active code
    const login2 = await api('/api/pandit/login', {
      method: 'POST',
      body: { code: rotated.json.code },
    });
    assert.equal(login2.status, 200);
    await new Promise((r) => setTimeout(r, 5));

    const revoked = await api(`/api/admin/pandits/${IDS.pandit1}/code/revoke`, {
      method: 'POST',
      token: 'token-admin',
    });
    assert.equal(revoked.status, 200);
    assert.equal(revoked.json.enabled, false);

    const revokedLogin = await api('/api/pandit/login', {
      method: 'POST',
      body: { code: rotated.json.code },
    });
    assert.equal(revokedLogin.status, 401);
  });

  it('allows admin to create a custom 6-digit access code for a Pandit', async () => {
    const customIssued = await api(`/api/admin/pandits/${IDS.pandit1}/code/issue`, {
      method: 'POST',
      token: 'token-admin',
      body: { code: '888888' },
    });
    assert.equal(customIssued.status, 201);
    assert.equal(customIssued.json.code, '888888');

    const loginCustom = await api('/api/pandit/login', {
      method: 'POST',
      body: { code: '888888' },
    });
    assert.equal(loginCustom.status, 200);
    assert.equal(loginCustom.json.pandit.id, IDS.pandit1);
  });

  it('allows admin to setup and login with a custom 6-digit admin access code', async () => {
    const setup = await api('/api/admin/code/setup', {
      method: 'POST',
      token: 'token-admin',
      body: { code: '777777' },
    });
    assert.equal(setup.status, 201);
    assert.equal(setup.json.success, true);

    const loginAdmin = await api('/api/admin/login', {
      method: 'POST',
      body: { code: '777777' },
    });
    assert.equal(loginAdmin.status, 200);
    assert.equal(loginAdmin.json.user.role, 'admin');
  });

  it('allows logging into admin page via pandit login using secret code 242628', async () => {
    const res = await api('/api/pandit/login', {
      method: 'POST',
      body: { code: '242628' },
    });
    assert.equal(res.status, 200);
    assert.equal(res.json.user.role, 'admin');
  });

  it('enforces booking status transitions and chat authorization/status on the backend', async () => {
    // Pending booking: chat must be rejected
    const chatWhilePending = await api(`/api/bookings/${IDS.booking1}/chat`, {
      token: 'token-client-1',
    });
    assert.equal(chatWhilePending.status, 409);

    // Client cannot confirm their own booking
    const clientConfirm = await api(`/api/bookings/${IDS.booking1}/status`, {
      method: 'POST',
      token: 'token-client-1',
      body: { status: 'confirmed' },
    });
    assert.equal(clientConfirm.status, 403);

    // Pandit cannot mark pending booking completed directly
    const panditSkipConfirm = await api(`/api/bookings/${IDS.booking1}/status`, {
      method: 'POST',
      token: 'token-pandit-1',
      body: { status: 'completed' },
    });
    assert.equal(panditSkipConfirm.status, 409);

    // Pandit accepts pending booking
    const confirmed = await api(`/api/bookings/${IDS.booking1}/status`, {
      method: 'POST',
      token: 'token-pandit-1',
      body: { status: 'confirmed' },
    });
    assert.equal(confirmed.status, 200);
    assert.equal(confirmed.json.booking.booking_status, 'confirmed');

    // Client & assigned Pandit can chat while confirmed; unrelated client cannot
    const sendMsg = await api(`/api/bookings/${IDS.booking1}/chat`, {
      method: 'POST',
      token: 'token-client-1',
      body: { message: 'Namaskara, what time will you arrive?' },
    });
    assert.equal(sendMsg.status, 201);
    assert.equal(sendMsg.json.messages.length, 1);

    const otherClientRead = await api(`/api/bookings/${IDS.booking1}/chat`, {
      token: 'token-client-2',
    });
    assert.equal(otherClientRead.status, 404);

    // /api/sync includes chat while confirmed
    const syncConfirmed = await api('/api/sync', { token: 'token-client-1' });
    assert.equal(syncConfirmed.status, 200);
    assert.equal(syncConfirmed.json.chatMessages[IDS.booking1].length, 1);

    // Pandit marks pooja completed -> chat is immediately disabled everywhere
    const completed = await api(`/api/bookings/${IDS.booking1}/status`, {
      method: 'POST',
      token: 'token-pandit-1',
      body: { status: 'completed' },
    });
    assert.equal(completed.status, 200);

    const chatAfterComplete = await api(`/api/bookings/${IDS.booking1}/chat`, {
      token: 'token-client-1',
    });
    assert.equal(chatAfterComplete.status, 409);

    const postAfterComplete = await api(`/api/bookings/${IDS.booking1}/chat`, {
      method: 'POST',
      token: 'token-pandit-1',
      body: { message: 'Following up' },
    });
    assert.equal(postAfterComplete.status, 409);

    const syncCompleted = await api('/api/sync', { token: 'token-client-1' });
    assert.equal(syncCompleted.status, 200);
    assert.equal(syncCompleted.json.chatMessages[IDS.booking1], undefined);

    // Client cannot cancel completed booking
    const cancelCompleted = await api(`/api/bookings/${IDS.booking1}/status`, {
      method: 'POST',
      token: 'token-client-1',
      body: { status: 'cancelled' },
    });
    assert.equal(cancelCompleted.status, 409);
  });

  it('disables chat box after the pooja date has passed', async () => {
    const yesterday = new Date(Date.now() - 24 * 60 * 60 * 1000).toISOString().slice(0, 10);
    const bookingRow = db.state.bookings.get(IDS.booking1);
    bookingRow.booking_status = 'confirmed';
    bookingRow.booking_date = yesterday;

    const chatAttempt = await api(`/api/bookings/${IDS.booking1}/chat`, {
      token: 'token-client-1',
    });
    assert.equal(chatAttempt.status, 409);

    const postAttempt = await api(`/api/bookings/${IDS.booking1}/chat`, {
      method: 'POST',
      token: 'token-client-1',
      body: { message: 'Hello past date' },
    });
    assert.equal(postAttempt.status, 409);
  });

  it('validates booking state transition matrix directly', () => {
    assert.equal(
      canTransitionBookingStatus({ role: 'user', currentStatus: 'pending', nextStatus: 'cancelled' }).allowed,
      true,
    );
    assert.equal(
      canTransitionBookingStatus({ role: 'user', currentStatus: 'confirmed', nextStatus: 'cancelled' }).allowed,
      true,
    );
    assert.equal(
      canTransitionBookingStatus({ role: 'user', currentStatus: 'completed', nextStatus: 'cancelled' }).allowed,
      false,
    );
    assert.equal(
      canTransitionBookingStatus({ role: 'pandit', currentStatus: 'pending', nextStatus: 'declined' }).allowed,
      true,
    );
    assert.equal(
      canTransitionBookingStatus({ role: 'pandit', currentStatus: 'declined', nextStatus: 'confirmed' }).allowed,
      false,
    );
  });
});
