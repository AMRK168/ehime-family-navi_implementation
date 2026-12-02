'use strict';

const { getPool } = require('./shared/db');
const { success, error, wrapHandler, getUserId, parseBody } = require('./shared/response');

async function handler(event) {
  const method = event.httpMethod;
  const path = event.resource;
  const userId = getUserId(event);
  const pool = getPool();

  if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');

  // POST /notifications/register - Register device token
  if (method === 'POST' && path === '/notifications/register') {
    const body = parseBody(event);
    return registerDevice(pool, body, userId);
  }

  // DELETE /notifications/register - Unregister device token
  if (method === 'DELETE' && path === '/notifications/register') {
    const body = parseBody(event);
    return unregisterDevice(pool, body, userId);
  }

  // PUT /notifications/settings - Update notification settings
  if (method === 'PUT' && path === '/notifications/settings') {
    const body = parseBody(event);
    return updateNotificationSettings(pool, body, userId);
  }

  // GET /notifications/settings - Get notification settings
  if (method === 'GET' && path === '/notifications/settings') {
    const query = event.queryStringParameters || {};
    return getNotificationSettings(pool, query.user_id || userId);
  }

  // POST /notifications/schedule-recommendation - Schedule recommendation notification
  if (method === 'POST' && path === '/notifications/schedule-recommendation') {
    const body = parseBody(event);
    return scheduleNotification(pool, body, userId, 'recommendation');
  }

  // POST /notifications/schedule-reminder - Schedule reminder notification
  if (method === 'POST' && path === '/notifications/schedule-reminder') {
    const body = parseBody(event);
    return scheduleNotification(pool, body, userId, 'reminder');
  }

  // DELETE /notifications/schedule/{id} - Cancel scheduled notification
  if (method === 'DELETE' && path === '/notifications/schedule/{id}') {
    const scheduleId = (event.pathParameters || {}).id;
    return cancelSchedule(pool, scheduleId, userId);
  }

  // GET /notifications/history - Get notification history
  if (method === 'GET' && path === '/notifications/history') {
    const query = event.queryStringParameters || {};
    return getNotificationHistory(pool, query, userId);
  }

  // POST /admin/notifications/broadcast - Broadcast to all users
  if (method === 'POST' && path === '/admin/notifications/broadcast') {
    const body = parseBody(event);
    return broadcastNotification(pool, body, userId);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

async function registerDevice(pool, body, userId) {
  const { device_token, platform, enabled } = body;
  if (!device_token) {
    return error(400, 'BAD_REQUEST', 'device_token is required');
  }

  // notification_settingsテーブルのdevice_tokenカラムにトークンを保存
  // テーブル構造: PRIMARY KEY (user_id), device_token VARCHAR(500)
  const existsCheck = await pool.query(
    'SELECT user_id FROM notification_settings WHERE user_id = $1',
    [userId]
  );

  if (existsCheck.rows.length === 0) {
    await pool.query(
      `INSERT INTO notification_settings (user_id, device_token)
       VALUES ($1, $2)`,
      [userId, device_token]
    );
  } else {
    await pool.query(
      `UPDATE notification_settings SET device_token = $1, updated_at = NOW()
       WHERE user_id = $2`,
      [device_token, userId]
    );
  }

  return success(200, { message: 'Device registered successfully' });
}

async function unregisterDevice(pool, body, userId) {
  const { device_token } = body;
  if (!device_token) {
    return error(400, 'BAD_REQUEST', 'device_token is required');
  }

  await pool.query(
    `UPDATE notification_settings SET device_token = NULL, updated_at = NOW()
     WHERE user_id = $1 AND device_token = $2`,
    [userId, device_token]
  );

  return success(200, { message: 'Device unregistered successfully' });
}

async function updateNotificationSettings(pool, body, userId) {
  const { frequency, day_of_week, time_slot, enabled } = body;

  const existsCheck = await pool.query(
    'SELECT user_id FROM notification_settings WHERE user_id = $1', [userId]
  );

  if (existsCheck.rows.length === 0) {
    await pool.query(
      `INSERT INTO notification_settings (user_id, frequency, day_of_week, time_slot)
       VALUES ($1, $2, $3, $4)`,
      [userId, frequency || 'weekly', day_of_week || 5, time_slot || 'evening']
    );
  } else {
    const fields = [];
    const params = [];
    let idx = 1;

    if (frequency) { fields.push(`frequency = $${idx}`); params.push(frequency); idx++; }
    if (day_of_week !== undefined) { fields.push(`day_of_week = $${idx}`); params.push(day_of_week); idx++; }
    if (time_slot) { fields.push(`time_slot = $${idx}`); params.push(time_slot); idx++; }
    if (enabled !== undefined) { fields.push(`enabled = $${idx}`); params.push(enabled); idx++; }

    if (fields.length > 0) {
      params.push(userId);
      await pool.query(
        `UPDATE notification_settings SET ${fields.join(', ')}, updated_at = NOW() WHERE user_id = $${idx}`,
        params
      );
    }
  }

  return success(200, { message: 'Notification settings updated' });
}

async function getNotificationSettings(pool, userId) {
  const result = await pool.query(
    `SELECT frequency, day_of_week, time_slot, device_token, enabled
     FROM notification_settings WHERE user_id = $1`,
    [userId]
  );

  if (result.rows.length === 0) {
    return success(200, { frequency: 'weekly', day_of_week: 5, time_slot: 'evening', enabled: true });
  }
  return success(200, result.rows[0]);
}

async function scheduleNotification(pool, body, userId, type) {
  const { event_id, scheduled_at } = body;

  const result = await pool.query(
    `INSERT INTO notification_schedules (user_id, type, event_id, scheduled_at, status)
     VALUES ($1, $2, $3, $4, 'pending')
     RETURNING schedule_id, type, event_id, scheduled_at, status`,
    [userId, type, event_id || null, scheduled_at || new Date().toISOString()]
  );

  const row = result.rows[0];
  return success(201, {
    schedule_id: row.schedule_id,
    type: row.type,
    event_id: row.event_id,
    next_delivery_at: row.scheduled_at,
    status: row.status,
  });
}

async function cancelSchedule(pool, scheduleId, userId) {
  const result = await pool.query(
    `DELETE FROM notification_schedules WHERE schedule_id = $1 AND user_id = $2 RETURNING schedule_id`,
    [scheduleId, userId]
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Schedule not found');
  }
  return success(200, { message: 'Schedule cancelled' });
}

async function getNotificationHistory(pool, query, userId) {
  const page = parseInt(query.page) || 1;
  const perPage = Math.min(parseInt(query.per_page) || 20, 50);
  const offset = (page - 1) * perPage;

  const result = await pool.query(
    `SELECT schedule_id, type, event_id, scheduled_at, status, created_at
     FROM notification_schedules
     WHERE user_id = $1
     ORDER BY created_at DESC
     LIMIT $2 OFFSET $3`,
    [userId, perPage, offset]
  );

  return success(200, { items: result.rows });
}

exports.handler = wrapHandler(handler);

// ═══════════════════════════════════════════════════════════════
// Admin: Broadcast Notification
// ═══════════════════════════════════════════════════════════════

async function broadcastNotification(pool, body, requesterId) {
  const { title, body: messageBody } = body;
  if (!title) return error(400, 'BAD_REQUEST', 'title is required');

  // 認可: auth_level >= 3
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  // device_tokenを持つ全ユーザーを取得
  const tokens = await pool.query(
    `SELECT user_id, device_token FROM notification_settings
     WHERE device_token IS NOT NULL AND device_token != ''`
  );

  // 送信ログをnotification_schedulesに記録
  await pool.query(
    `INSERT INTO notification_schedules (user_id, type, scheduled_at, status)
     VALUES ($1, 'broadcast', NOW(), 'sent')`,
    [requesterId]
  );

  // NOTE: 実際のFCM/SNS送信はPhase 2で実装
  // 現時点では送信対象のデバイス数を返す
  return success(200, {
    message: '通知送信をスケジュールしました',
    target_devices: tokens.rows.length,
    title: title,
    body: messageBody || '',
  });
}
