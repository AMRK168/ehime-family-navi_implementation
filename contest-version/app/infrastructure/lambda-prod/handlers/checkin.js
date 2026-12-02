'use strict';

const { getPool } = require('./shared/db');
const { success, error, wrapHandler, getUserId, getUserEmail, parseBody } = require('./shared/response');

async function handler(event) {
  const method = event.httpMethod;
  const path = event.resource;
  const query = event.queryStringParameters || {};
  const userId = getUserId(event);
  const pool = getPool();

  if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');

  // POST /checkin - Create checkin
  if (method === 'POST' && path === '/checkin') {
    const body = parseBody(event);
    return createCheckin(pool, body, userId);
  }

  // GET /checkin/status - Check if already checked in
  if (method === 'GET' && path === '/checkin/status') {
    return getCheckinStatus(pool, query, userId);
  }

  // GET /checkin/history - Get checkin history
  if (method === 'GET' && path === '/checkin/history') {
    return getHistory(pool, userId, query);
  }

  // GET /checkin/qr-token - Generate daily QR token
  if (method === 'GET' && path === '/checkin/qr-token') {
    return generateQrToken(query, userId);
  }

  // GET /posting-rights - Get user's valid posting rights
  if (method === 'GET' && path === '/posting-rights') {
    return getPostingRights(pool, userId);
  }

  // ═══ Reservations ═══
  // POST /reservations - Create reservation
  if (method === 'POST' && path === '/reservations') {
    const reservations = require('./reservations');
    return reservations.handler(event);
  }
  // GET /reservations - List reservations
  if (method === 'GET' && path === '/reservations') {
    const reservations = require('./reservations');
    return reservations.handler(event);
  }
  // DELETE /reservations/{id} - Cancel reservation
  if (method === 'DELETE' && path === '/reservations/{id}') {
    const reservations = require('./reservations');
    return reservations.handler(event);
  }
  // GET /reservations/calendar - Calendar view
  if (method === 'GET' && path === '/reservations/calendar') {
    const reservations = require('./reservations');
    return reservations.handler(event);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

async function createCheckin(pool, body, userId) {
  const { event_id, timestamp } = body;
  if (!event_id) return error(400, 'BAD_REQUEST', 'event_id is required');

  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    // 認証ユーザーがusersテーブルに存在するか確認（FK制約対策）
    const userCheck = await client.query(
      'SELECT user_id FROM users WHERE user_id = $1',
      [userId]
    );
    if (userCheck.rows.length === 0) {
      await client.query(
        `INSERT INTO users (user_id, display_name, email, account_type, account_mode)
         VALUES ($1, $2, $3, 'consumer', 'personal')
         ON CONFLICT (user_id) DO NOTHING`,
        [userId, 'ユーザー', `${userId}@unregistered.local`]
      );
    }

    // Layer 4: 60秒間隔制限（異なるイベントでも同一ユーザーに適用）
    const intervalCheck = await client.query(
      `SELECT checkin_at FROM checkin_records
       WHERE user_id = $1
       ORDER BY checkin_at DESC LIMIT 1`,
      [userId]
    );
    if (intervalCheck.rows.length > 0) {
      const lastCheckin = new Date(intervalCheck.rows[0].checkin_at);
      const now = new Date();
      const diffSeconds = (now - lastCheckin) / 1000;
      if (diffSeconds < 60) {
        await client.query('ROLLBACK');
        return error(429, 'CHECKIN_RATE_LIMITED', `チェックインは60秒間隔が必要です（残り${Math.ceil(60 - diffSeconds)}秒）`);
      }
    }

    // Layer 2: 重複チェックイン防止（同一ユーザー + 同一イベント + 同日）
    const today = new Date(timestamp || Date.now()).toISOString().split('T')[0];
    const dupCheck = await client.query(
      `SELECT id FROM checkin_records
       WHERE user_id = $1 AND event_id = $2 AND DATE(checkin_at) = $3`,
      [userId, event_id, today]
    );
    if (dupCheck.rows.length > 0) {
      await client.query('ROLLBACK');
      return error(409, 'CHECKIN_DUPLICATE', 'Already checked in to this event today');
    }

    // Layer 3: 時間ウィンドウ検証（イベント開催時間内のみ許可）
    // Verify event exists and check time window
    const eventCheck = await client.query(
      'SELECT event_id, sponsor_id, start_time, end_time FROM events WHERE event_id = $1',
      [event_id]
    );
    if (eventCheck.rows.length === 0) {
      await client.query('ROLLBACK');
      return error(404, 'NOT_FOUND', 'Event not found');
    }

    // 時間ウィンドウが設定されている場合のみ検証（未設定時はスキップ）
    const eventRow = eventCheck.rows[0];
    if (eventRow.start_time && eventRow.end_time) {
      const now = new Date();
      const startTime = new Date(eventRow.start_time);
      const endTime = new Date(eventRow.end_time);
      if (now < startTime || now > endTime) {
        await client.query('ROLLBACK');
        return error(403, 'CHECKIN_TIME_WINDOW', 'イベントの開催時間外です');
      }
    }

    // Determine points reward (base 10, gold sponsor 20, silver 15)
    const sponsorId = eventCheck.rows[0].sponsor_id;
    let pointsReward = 10;
    let sponsorRank = null;
    if (sponsorId) {
      const sponsorCheck = await client.query(
        'SELECT rank FROM sponsors WHERE sponsor_id = $1', [sponsorId]
      );
      if (sponsorCheck.rows.length > 0) {
        sponsorRank = sponsorCheck.rows[0].rank;
        if (sponsorRank === 'gold') pointsReward = 20;
        else if (sponsorRank === 'silver') pointsReward = 15;
      }
    }

    // Create checkin record
    const checkin = await client.query(
      `INSERT INTO checkin_records (user_id, event_id, checkin_at, points_awarded, sponsor_rank)
       VALUES ($1, $2, NOW(), $3, $4) RETURNING *`,
      [userId, event_id, pointsReward, sponsorRank]
    );

    // Award points (upsert into point_balances)
    await client.query(
      `INSERT INTO point_balances (user_id, balance)
       VALUES ($1, $2)
       ON CONFLICT (user_id) DO UPDATE SET balance = point_balances.balance + $2`,
      [userId, pointsReward]
    );

    // Record point transaction
    await client.query(
      `INSERT INTO point_transactions (user_id, amount, reason, transaction_type, related_entity_id)
       VALUES ($1, $2, 'チェックイン報酬', 'earn', $3)`,
      [userId, pointsReward, checkin.rows[0].id]
    );

    // 発信権付与（1イベント1権利、再チェックイン時は期限リセット）
    await client.query(
      `INSERT INTO posting_rights (user_id, event_id, granted_at, expires_at)
       VALUES ($1, $2, NOW(), NOW() + INTERVAL '7 days')
       ON CONFLICT (user_id, event_id) DO UPDATE SET
         granted_at = NOW(),
         expires_at = NOW() + INTERVAL '7 days',
         is_consumed = CASE
           WHEN posting_rights.is_consumed = true THEN false
           ELSE posting_rights.is_consumed
         END,
         consumed_at = CASE
           WHEN posting_rights.is_consumed = true THEN NULL
           ELSE posting_rights.consumed_at
         END`,
      [userId, event_id]
    );

    await client.query('COMMIT');

    return success(201, {
      success: true,
      event_id: event_id,
      points_awarded: pointsReward,
      checkin_at: checkin.rows[0].checkin_at,
    });
  } catch (err) {
    await client.query('ROLLBACK');
    console.error('Checkin transaction error:', err);
    return error(500, 'CHECKIN_ERROR', 'Checkin failed');
  } finally {
    client.release();
  }
}

async function getCheckinStatus(pool, query, userId) {
  const eventId = query.event_id;
  if (!eventId) return error(400, 'BAD_REQUEST', 'event_id is required');

  const today = new Date().toISOString().split('T')[0];
  const result = await pool.query(
    `SELECT id FROM checkin_records
     WHERE user_id = $1 AND event_id = $2 AND DATE(checkin_at) = $3`,
    [userId, eventId, today]
  );

  return success(200, { is_checked_in: result.rows.length > 0 });
}

async function getHistory(pool, userId, query) {
  const page = parseInt(query.page) || 1;
  const perPage = Math.min(parseInt(query.per_page) || 50, 50);
  const offset = (page - 1) * perPage;

  const result = await pool.query(
    `SELECT cr.id, cr.user_id, cr.event_id, cr.checkin_at, cr.points_awarded, cr.sponsor_rank,
            e.title as event_title
     FROM checkin_records cr
     LEFT JOIN events e ON e.event_id = cr.event_id
     WHERE cr.user_id = $1
     ORDER BY cr.checkin_at DESC
     LIMIT $2 OFFSET $3`,
    [userId, perPage, offset]
  );

  return success(200, { items: result.rows });
}

const crypto = require('crypto');

function generateQrToken(query, userId) {
  const eventId = query.event_id;
  if (!eventId) return error(400, 'BAD_REQUEST', 'event_id is required');

  const secret = process.env.QR_TOKEN_SECRET || process.env.DB_PASSWORD || 'ehime-navi-default-secret';
  const today = new Date().toISOString().slice(0, 10);
  const payload = `${today}_${eventId}_${userId}`;
  const token = crypto.createHmac('sha256', secret).update(payload).digest('hex').substring(0, 16);

  const expiresAt = new Date();
  expiresAt.setHours(23, 59, 59, 999);

  return success(200, {
    token,
    event_id: eventId,
    user_id: userId,
    expires_at: expiresAt.toISOString(),
  });
}

async function getPostingRights(pool, userId) {
  // ユーザー種別を確認
  const userCheck = await pool.query(
    'SELECT account_type, auth_level FROM users WHERE user_id = $1',
    [userId]
  );
  const accountType = userCheck.rows.length > 0 ? userCheck.rows[0].account_type : 'consumer';
  const authLevel = userCheck.rows.length > 0 ? userCheck.rows[0].auth_level : 0;

  // 管理者は無制限
  if (accountType === 'staff' || authLevel >= 8) {
    return success(200, {
      posting_rights: [],
      count: 999,
      account_type: accountType,
      unlimited: true,
    });
  }

  // チェックイン連動発信権（全ユーザー共通）
  const checkinRights = await pool.query(
    `SELECT pr.id, pr.event_id, e.title AS event_title,
            pr.granted_at, pr.expires_at, pr.is_consumed
     FROM posting_rights pr
     JOIN events e ON e.event_id = pr.event_id
     WHERE pr.user_id = $1
       AND pr.is_consumed = false
       AND pr.expires_at > NOW()
     ORDER BY pr.granted_at DESC`,
    [userId]
  );

  // 事業者/メディアのDaily Token
  let dailyToken = null;
  if (accountType === 'business' || accountType === 'media') {
    const maxPosts = accountType === 'media' ? 5 : 3;

    // 今日のトークンを取得 or 作成
    const tokenResult = await pool.query(
      `INSERT INTO daily_posting_tokens (user_id, token_date, max_posts)
       VALUES ($1, CURRENT_DATE, $2)
       ON CONFLICT (user_id, token_date) DO UPDATE SET user_id = $1
       RETURNING max_posts, used_count`,
      [userId, maxPosts]
    );

    dailyToken = {
      max_posts: tokenResult.rows[0].max_posts,
      used_count: tokenResult.rows[0].used_count,
      remaining: tokenResult.rows[0].max_posts - tokenResult.rows[0].used_count,
    };
  }

  return success(200, {
    posting_rights: checkinRights.rows,
    count: checkinRights.rows.length + (dailyToken ? dailyToken.remaining : 0),
    account_type: accountType,
    daily_token: dailyToken,
    unlimited: false,
  });
}

exports.handler = wrapHandler(handler);
