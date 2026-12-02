'use strict';

const { getPool } = require('./shared/db');
const { success, error, wrapHandler, getUserId, parseBody } = require('./shared/response');

async function handler(event) {
  // EventBridge からの定期実行（URL適格性判定）
  if (event.action === 'validate_urls') {
    const validator = require('./url-validator');
    return validator.handler(event);
  }

  // EventBridge からの定期実行（スクレイパー）
  if (event.action === 'scrape' || (!event.httpMethod && !event.resource)) {
    const scraper = require('./event-scraper');
    return scraper.handler(event);
  }

  const method = event.httpMethod;
  const path = event.resource;
  const pathParams = event.pathParameters || {};
  const query = event.queryStringParameters || {};
  const pool = getPool();

  // GET /events - Search events
  if (method === 'GET' && path === '/events') {
    return searchEvents(pool, query);
  }

  // GET /events/{id} - Get event detail
  if (method === 'GET' && path === '/events/{id}') {
    return getEventById(pool, pathParams.id);
  }

  // PUT /events/{id} - Update event (staff only)
  if (method === 'PUT' && path === '/events/{id}') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    const body = parseBody(event);
    return updateEvent(pool, pathParams.id, body, userId);
  }

  // POST /events/reset - Reset events (dev only)
  if (method === 'POST' && path === '/events/reset') {
    return success(200, { message: 'Reset not implemented in production' });
  }

  // GET /admin/kpi - KPI data for reporting
  if (method === 'GET' && path === '/admin/kpi') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return getKpiData(pool, userId);
  }

  // GET /admin/businesses - Business list
  if (method === 'GET' && path === '/admin/businesses') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return getBusinesses(pool, userId);
  }

  // GET /admin/feature-flags - Feature flags
  if (method === 'GET' && path === '/admin/feature-flags') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return getFeatureFlags(pool);
  }

  // PUT /admin/feature-flags/{key}/toggle - Toggle feature flag
  if (method === 'PUT' && path === '/admin/feature-flags/{key}/toggle') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return toggleFeatureFlag(pool, pathParams.key, userId);
  }

  // ═══ Business Applications ═══

  // GET /admin/applications - List business applications
  if (method === 'GET' && path === '/admin/applications') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return getApplications(pool, userId);
  }

  // POST /admin/applications - Create business application
  if (method === 'POST' && path === '/admin/applications') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    const body = parseBody(event);
    return createApplication(pool, body, userId);
  }

  // PUT /admin/applications/{id}/approve - Approve application
  if (method === 'PUT' && path === '/admin/applications/{id}/approve') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return approveApplication(pool, pathParams.id, userId);
  }

  // PUT /admin/applications/{id}/reject - Reject application
  if (method === 'PUT' && path === '/admin/applications/{id}/reject') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    const body = parseBody(event);
    return rejectApplication(pool, pathParams.id, body, userId);
  }

  // ═══ Announcements ═══

  // GET /announcements - Public announcements (for main app)
  if (method === 'GET' && path === '/announcements') {
    return getPublicAnnouncements(pool);
  }

  // GET /admin/announcements - All announcements (admin)
  if (method === 'GET' && path === '/admin/announcements') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return getAdminAnnouncements(pool, userId);
  }

  // POST /admin/announcements - Create announcement
  if (method === 'POST' && path === '/admin/announcements') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    const body = parseBody(event);
    return createAnnouncement(pool, body, userId);
  }

  // PUT /admin/announcements/{id} - Update announcement
  if (method === 'PUT' && path === '/admin/announcements/{id}') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    const body = parseBody(event);
    return updateAnnouncement(pool, pathParams.id, body, userId);
  }

  // PUT /admin/announcements/{id}/publish - Publish announcement
  if (method === 'PUT' && path === '/admin/announcements/{id}/publish') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return publishAnnouncement(pool, pathParams.id, userId);
  }

  // DELETE /admin/announcements/{id} - Delete announcement
  if (method === 'DELETE' && path === '/admin/announcements/{id}') {
    const userId = getUserId(event);
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return deleteAnnouncement(pool, pathParams.id, userId);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

async function searchEvents(pool, query) {
  const { keyword, categories, lat, lng, radius, startDate, endDate } = query;
  const limit = Math.min(parseInt(query.limit) || 50, 100);

  let sql = `SELECT event_id as id, title, description, category, sponsor_id,
             requires_reservation, date_time, latitude, longitude, address,
             image_url, reservation_url, created_at
             FROM events WHERE
               CASE
                 WHEN date_time IS NOT NULL THEN date_time >= NOW()
                 ELSE created_at + INTERVAL '30 days' >= NOW()
               END`;
  const params = [];
  let idx = 1;

  if (keyword) {
    sql += ` AND (title ILIKE '%' || $${idx} || '%' OR description ILIKE '%' || $${idx} || '%')`;
    params.push(keyword);
    idx++;
  }

  if (categories) {
    const catList = categories.split(',');
    sql += ` AND category = ANY($${idx})`;
    params.push(catList);
    idx++;
  }

  if (lat && lng && radius) {
    sql += ` AND (latitude - $${idx})^2 + (longitude - $${idx + 1})^2 <= ($${idx + 2}/111.0)^2`;
    params.push(parseFloat(lat), parseFloat(lng), parseFloat(radius));
    idx += 3;
  }

  if (startDate) {
    sql += ` AND date_time >= $${idx}`;
    params.push(startDate);
    idx++;
  }

  if (endDate) {
    sql += ` AND date_time <= $${idx}`;
    params.push(endDate);
    idx++;
  }

  sql += ` ORDER BY date_time ASC NULLS LAST LIMIT $${idx}`;
  params.push(limit);

  const result = await pool.query(sql, params);

  // 各イベントに掲載期限（display_deadline）を付与
  const items = result.rows.map(row => {
    let displayDeadline;
    if (row.date_time) {
      displayDeadline = row.date_time;
    } else if (row.created_at) {
      const d = new Date(row.created_at);
      d.setDate(d.getDate() + 30);
      displayDeadline = d.toISOString();
    }
    return { ...row, display_deadline: displayDeadline };
  });

  // Dart側は { items: [...], total: N } を期待
  return success(200, { items, total: items.length });
}

async function getEventById(pool, id) {
  const result = await pool.query(
    `SELECT event_id as id, title, description, category, sponsor_id,
     requires_reservation, date_time, latitude, longitude, address,
     image_url, reservation_url
     FROM events WHERE event_id = $1`, [id]
  );
  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Event not found');
  }
  return success(200, result.rows[0]);
}

async function updateEvent(pool, id, body, userId) {
  // 認可チェック: business または staff アカウントのみ許可
  const userCheck = await pool.query(
    'SELECT account_type FROM users WHERE user_id = $1',
    [userId]
  );
  if (userCheck.rows.length === 0) {
    return error(403, 'FORBIDDEN', 'User not found');
  }
  const accountType = userCheck.rows[0].account_type;
  if (accountType !== 'business' && accountType !== 'staff') {
    return error(403, 'FORBIDDEN', 'Only business or staff accounts can update events');
  }

  const fields = [];
  const params = [];
  let idx = 1;

  const allowedFields = ['title', 'description', 'category', 'date_time',
    'address', 'latitude', 'longitude', 'image_url', 'requires_reservation'];
  for (const field of allowedFields) {
    if (body[field] !== undefined) {
      // 入力バリデーション: 文字列フィールドは最大長チェック
      if (typeof body[field] === 'string' && body[field].length > 2000) {
        return error(400, 'BAD_REQUEST', `${field} must be 2000 characters or less`);
      }
      fields.push(`${field} = $${idx}`);
      params.push(body[field]);
      idx++;
    }
  }

  if (fields.length === 0) {
    return error(400, 'BAD_REQUEST', 'No fields to update');
  }

  params.push(id);
  const sql = `UPDATE events SET ${fields.join(', ')}, updated_at = NOW()
               WHERE event_id = $${idx}
               RETURNING event_id as id, title, description, category, sponsor_id,
               requires_reservation, date_time, latitude, longitude, address,
               image_url, reservation_url`;
  const result = await pool.query(sql, params);

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Event not found');
  }
  return success(200, result.rows[0]);
}

exports.handler = wrapHandler(handler);

// ═══════════════════════════════════════════════════════════════
// Admin endpoints
// ═══════════════════════════════════════════════════════════════

async function getKpiData(pool, requesterId) {
  // 認可: auth_level >= 3
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  // MAU: 過去30日にチェックインまたは投稿したユーザー数
  const mauResult = await pool.query(`
    SELECT COUNT(DISTINCT user_id) AS mau FROM (
      SELECT user_id FROM checkin_records WHERE checkin_at >= NOW() - INTERVAL '30 days'
      UNION
      SELECT user_id FROM spot_posts WHERE created_at >= NOW() - INTERVAL '30 days'
    ) active_users
  `);

  // 総チェックイン数
  const checkinResult = await pool.query('SELECT COUNT(*) AS total FROM checkin_records');

  // 総投稿数
  const postResult = await pool.query('SELECT COUNT(*) AS total FROM spot_posts');

  // 総ユーザー数
  const userResult = await pool.query("SELECT COUNT(*) AS total FROM users WHERE account_type = 'consumer'");

  // アクティブ事業者数
  const bizResult = await pool.query("SELECT COUNT(*) AS total FROM businesses WHERE status = 'active'");

  return success(200, {
    kpiData: [{
      date: new Date().toISOString().slice(0, 10),
      mau: parseInt(mauResult.rows[0].mau),
      dau: 0,
      newUsers: 0,
      checkins: parseInt(checkinResult.rows[0].total),
      activeBusinesses: parseInt(bizResult.rows[0].total),
      posts: parseInt(postResult.rows[0].total),
      totalUsers: parseInt(userResult.rows[0].total),
    }],
  });
}

async function getBusinesses(pool, requesterId) {
  // 認可: auth_level >= 3
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const result = await pool.query(
    `SELECT business_id AS id, name, tier, area, address, status, registered_at,
            instagram_linked, last_sync_at, child_friendly_features
     FROM businesses
     ORDER BY registered_at DESC`
  );

  return success(200, { businesses: result.rows });
}

async function getFeatureFlags(pool) {
  const result = await pool.query(
    'SELECT key, label, enabled, updated_at, updated_by FROM feature_flags ORDER BY key'
  );
  return success(200, { flags: result.rows });
}

async function toggleFeatureFlag(pool, key, requesterId) {
  // 認可: auth_level >= 8 (platform_admin)
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 8) {
    return error(403, 'FORBIDDEN', 'Only platform admins can toggle feature flags');
  }

  const result = await pool.query(
    `UPDATE feature_flags SET enabled = NOT enabled, updated_at = NOW(), updated_by = $1
     WHERE key = $2 RETURNING key, label, enabled, updated_at`,
    [requesterId, key]
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Feature flag not found');
  }

  return success(200, result.rows[0]);
}

// ═══════════════════════════════════════════════════════════════
// Business Applications
// ═══════════════════════════════════════════════════════════════

async function getApplications(pool, requesterId) {
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const result = await pool.query(
    `SELECT application_id, tenant_id, business_name, representative_name,
            phone, email, address, business_type, requested_tier,
            description, status, reviewed_by, reviewed_at, rejection_reason,
            created_at, updated_at
     FROM business_applications
     ORDER BY created_at DESC`
  );

  return success(200, { applications: result.rows });
}

async function createApplication(pool, body, requesterId) {
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const { business_name, representative_name, phone, email,
          address, business_type, requested_tier, description } = body;

  if (!business_name || !representative_name) {
    return error(400, 'BAD_REQUEST', 'business_name and representative_name are required');
  }

  const result = await pool.query(
    `INSERT INTO business_applications
     (tenant_id, business_name, representative_name, phone, email,
      address, business_type, requested_tier, description, status)
     VALUES ('tenant_ehime', $1, $2, $3, $4, $5, $6, $7, $8, 'pending')
     RETURNING *`,
    [business_name, representative_name, phone || null, email || null,
     address || null, business_type || null, requested_tier || 'tier1',
     description || null]
  );

  return success(201, { application: result.rows[0] });
}

async function approveApplication(pool, applicationId, requesterId) {
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    // 申請を承認
    const appResult = await client.query(
      `UPDATE business_applications
       SET status = 'approved', reviewed_by = $1, reviewed_at = NOW(), updated_at = NOW()
       WHERE application_id = $2 AND status = 'pending'
       RETURNING *`,
      [requesterId, applicationId]
    );

    if (appResult.rows.length === 0) {
      await client.query('ROLLBACK');
      return error(404, 'NOT_FOUND', 'Application not found or already processed');
    }

    const app = appResult.rows[0];

    // businessesテーブルに自動登録
    await client.query(
      `INSERT INTO businesses (tenant_id, name, tier, area, address, status)
       VALUES ($1, $2, $3, $4, $5, 'active')`,
      [app.tenant_id, app.business_name, app.requested_tier || 'tier1',
       null, app.address]
    );

    await client.query('COMMIT');
    return success(200, { message: '事業者を承認しました', application: appResult.rows[0] });
  } catch (err) {
    await client.query('ROLLBACK');
    console.error('approveApplication error:', err);
    return error(500, 'INTERNAL_ERROR', 'Approval failed');
  } finally {
    client.release();
  }
}

async function rejectApplication(pool, applicationId, body, requesterId) {
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const { rejection_reason } = body;
  if (!rejection_reason) {
    return error(400, 'BAD_REQUEST', 'rejection_reason is required');
  }

  const result = await pool.query(
    `UPDATE business_applications
     SET status = 'rejected', reviewed_by = $1, reviewed_at = NOW(),
         rejection_reason = $2, updated_at = NOW()
     WHERE application_id = $3 AND status = 'pending'
     RETURNING *`,
    [requesterId, rejection_reason, applicationId]
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Application not found or already processed');
  }

  return success(200, { message: '申請を却下しました', application: result.rows[0] });
}

// ═══════════════════════════════════════════════════════════════
// Announcements
// ═══════════════════════════════════════════════════════════════

async function getPublicAnnouncements(pool) {
  const result = await pool.query(
    `SELECT announcement_id, title, body, category, published_at
     FROM announcements
     WHERE is_published = true AND published_at <= NOW()
       AND (expires_at IS NULL OR expires_at > NOW())
     ORDER BY published_at DESC
     LIMIT 50`
  );
  return success(200, { announcements: result.rows });
}

async function getAdminAnnouncements(pool, requesterId) {
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const result = await pool.query(
    `SELECT announcement_id, title, body, category, is_published,
            published_at, expires_at, created_by, created_at, updated_at
     FROM announcements
     ORDER BY created_at DESC`
  );
  return success(200, { announcements: result.rows });
}

async function createAnnouncement(pool, body, requesterId) {
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const { title, body: announcementBody, category, published_at } = body;
  if (!title || !announcementBody) {
    return error(400, 'BAD_REQUEST', 'title and body are required');
  }

  const validCategories = ['general', 'event', 'maintenance', 'urgent'];
  const cat = validCategories.includes(category) ? category : 'general';

  const result = await pool.query(
    `INSERT INTO announcements (tenant_id, title, body, category, published_at, is_published, created_by)
     VALUES ('tenant_ehime', $1, $2, $3, $4, false, $5)
     RETURNING *`,
    [title, announcementBody, cat, published_at || null, requesterId]
  );

  return success(201, { announcement: result.rows[0] });
}

async function updateAnnouncement(pool, announcementId, body, requesterId) {
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const { title, body: announcementBody, category, expires_at } = body;
  const fields = [];
  const params = [];
  let idx = 1;

  if (title) { fields.push(`title = $${idx}`); params.push(title); idx++; }
  if (announcementBody) { fields.push(`body = $${idx}`); params.push(announcementBody); idx++; }
  if (category) { fields.push(`category = $${idx}`); params.push(category); idx++; }
  if (expires_at !== undefined) { fields.push(`expires_at = $${idx}`); params.push(expires_at); idx++; }

  if (fields.length === 0) {
    return error(400, 'BAD_REQUEST', 'No fields to update');
  }

  params.push(announcementId);
  const result = await pool.query(
    `UPDATE announcements SET ${fields.join(', ')}, updated_at = NOW()
     WHERE announcement_id = $${idx}
     RETURNING *`,
    params
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Announcement not found');
  }

  return success(200, { announcement: result.rows[0] });
}

async function publishAnnouncement(pool, announcementId, requesterId) {
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const result = await pool.query(
    `UPDATE announcements
     SET is_published = true, published_at = NOW(), updated_at = NOW()
     WHERE announcement_id = $1
     RETURNING *`,
    [announcementId]
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Announcement not found');
  }

  return success(200, { announcement: result.rows[0] });
}

async function deleteAnnouncement(pool, announcementId, requesterId) {
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const result = await pool.query(
    'DELETE FROM announcements WHERE announcement_id = $1 RETURNING announcement_id',
    [announcementId]
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Announcement not found');
  }

  return success(200, { message: 'お知らせを削除しました' });
}
