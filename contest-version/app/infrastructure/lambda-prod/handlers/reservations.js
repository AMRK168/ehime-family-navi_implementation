'use strict';

/**
 * イベント予約サービス
 * 
 * ユーザーがイベントに日付指定で予約し、カレンダーに自動登録される。
 * DBにはデータを永続保存し、再掲載時は上書き対応。
 */

const { getPool } = require('./shared/db');
const { success, error, wrapHandler, getUserId, parseBody } = require('./shared/response');

async function handler(event) {
  const method = event.httpMethod;
  const path = event.resource;
  const pathParams = event.pathParameters || {};
  const query = event.queryStringParameters || {};
  const userId = getUserId(event);
  const pool = getPool();

  if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');

  // POST /reservations - 予約作成
  if (method === 'POST' && path === '/reservations') {
    const body = parseBody(event);
    return createReservation(pool, body, userId);
  }

  // GET /reservations - 予約一覧
  if (method === 'GET' && path === '/reservations') {
    return getReservations(pool, query, userId);
  }

  // DELETE /reservations/{id} - 予約キャンセル
  if (method === 'DELETE' && path === '/reservations/{id}') {
    return cancelReservation(pool, pathParams.id, userId);
  }

  // GET /reservations/calendar - カレンダー表示用
  if (method === 'GET' && path === '/reservations/calendar') {
    return getCalendar(pool, query, userId);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

/**
 * 予約作成
 */
async function createReservation(pool, body, userId) {
  const { event_id, reserved_date } = body;

  if (!event_id) return error(400, 'BAD_REQUEST', 'event_id is required');
  if (!reserved_date) return error(400, 'BAD_REQUEST', 'reserved_date is required');

  // 日付形式バリデーション (YYYY-MM-DD)
  if (!/^\d{4}-\d{2}-\d{2}$/.test(reserved_date)) {
    return error(400, 'BAD_REQUEST', 'reserved_date must be YYYY-MM-DD format');
  }

  // イベント存在確認 + 掲載期限取得
  const eventCheck = await pool.query(
    `SELECT event_id, date_time, created_at FROM events WHERE event_id = $1`,
    [event_id]
  );
  if (eventCheck.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Event not found');
  }

  // 掲載期限を算出
  const event = eventCheck.rows[0];
  let deadline;
  if (event.date_time) {
    deadline = new Date(event.date_time);
  } else {
    deadline = new Date(event.created_at);
    deadline.setDate(deadline.getDate() + 30);
  }

  // 予約日が掲載期限を超えていないかバリデーション
  const reservedDateObj = new Date(reserved_date + 'T23:59:59Z');
  if (reservedDateObj > deadline) {
    return error(400, 'BAD_REQUEST', `reserved_date must be on or before ${deadline.toISOString().split('T')[0]}`);
  }

  // 予約日が過去でないかバリデーション
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const reservedDay = new Date(reserved_date + 'T00:00:00Z');
  if (reservedDay < today) {
    return error(400, 'BAD_REQUEST', 'reserved_date must not be in the past');
  }

  // 重複チェック + INSERT（UNIQUE制約でも保護）
  try {
    const result = await pool.query(
      `INSERT INTO event_reservations (user_id, event_id, reserved_date, status)
       VALUES ($1, $2, $3, 'active')
       RETURNING reservation_id, event_id, reserved_date, status, created_at`,
      [userId, event_id, reserved_date]
    );

    return success(201, result.rows[0]);
  } catch (err) {
    if (err.code === '23505') {
      // UNIQUE制約違反 = 重複
      return error(409, 'DUPLICATE', 'Already reserved for this event on this date');
    }
    throw err;
  }
}

/**
 * 予約一覧取得
 */
async function getReservations(pool, query, userId) {
  const status = query.status || 'active';

  let sql = `
    SELECT r.reservation_id, r.event_id, r.reserved_date, r.status, r.created_at,
           e.title AS event_title, e.category AS event_category,
           e.date_time AS event_date_time, e.address AS event_address
    FROM event_reservations r
    JOIN events e ON e.event_id = r.event_id
    WHERE r.user_id = $1`;
  const params = [userId];

  if (status !== 'all') {
    sql += ` AND r.status = $2`;
    params.push(status);
  }

  sql += ` ORDER BY r.reserved_date ASC`;

  const result = await pool.query(sql, params);
  return success(200, { items: result.rows });
}

/**
 * 予約キャンセル
 */
async function cancelReservation(pool, reservationId, userId) {
  const result = await pool.query(
    `UPDATE event_reservations
     SET status = 'cancelled', cancelled_at = NOW()
     WHERE reservation_id = $1 AND user_id = $2 AND status = 'active'
     RETURNING reservation_id`,
    [reservationId, userId]
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Reservation not found');
  }

  return success(200, { message: '予約をキャンセルしました' });
}

/**
 * カレンダー表示用（月単位）
 */
async function getCalendar(pool, query, userId) {
  const month = query.month;
  if (!month || !/^\d{4}-\d{2}$/.test(month)) {
    return error(400, 'BAD_REQUEST', 'month parameter required (YYYY-MM format)');
  }

  const startDate = `${month}-01`;
  const endDate = `${month}-31`; // PostgreSQL handles month overflow gracefully

  const result = await pool.query(
    `SELECT r.reservation_id, r.event_id, r.reserved_date,
            e.title, e.category, e.address
     FROM event_reservations r
     JOIN events e ON e.event_id = r.event_id
     WHERE r.user_id = $1 AND r.status = 'active'
       AND r.reserved_date >= $2 AND r.reserved_date <= $3
     ORDER BY r.reserved_date ASC`,
    [userId, startDate, endDate]
  );

  // 日付でグルーピング
  const dates = {};
  for (const row of result.rows) {
    const dateKey = row.reserved_date.toISOString().split('T')[0];
    if (!dates[dateKey]) dates[dateKey] = [];
    dates[dateKey].push({
      reservation_id: row.reservation_id,
      event_id: row.event_id,
      title: row.title,
      category: row.category,
      address: row.address,
    });
  }

  return success(200, { dates });
}

exports.handler = wrapHandler(handler);
