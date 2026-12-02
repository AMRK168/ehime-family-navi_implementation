'use strict';

const { getPool } = require('./shared/db');
const { success, error, wrapHandler, getUserId, getUserEmail, parseBody } = require('./shared/response');

async function handler(event) {
  const method = event.httpMethod;
  const path = event.resource;
  const pathParams = event.pathParameters || {};
  const query = event.queryStringParameters || {};
  const userId = getUserId(event);
  const pool = getPool();

  // GET /posts
  if (method === 'GET' && path === '/posts') {
    return getPosts(pool, query, userId);
  }

  // POST /posts
  if (method === 'POST' && path === '/posts') {
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    const body = parseBody(event);
    return createPost(pool, body, userId);
  }

  // POST /posts/{id}/want-to-go
  if (method === 'POST' && path === '/posts/{id}/want-to-go') {
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return toggleWantToGo(pool, pathParams.id, userId);
  }

  // POST /posts/{id}/view - Record view
  if (method === 'POST' && path === '/posts/{id}/view') {
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return recordView(pool, pathParams.id, userId);
  }

  // POST /posts/{id}/report
  if (method === 'POST' && path === '/posts/{id}/report') {
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    const body = parseBody(event);
    return reportPost(pool, pathParams.id, body, userId);
  }

  // GET /admin/posts/flagged - Get reported posts
  if (method === 'GET' && path === '/admin/posts/flagged') {
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return getFlaggedPosts(pool, userId);
  }

  // PUT /admin/posts/{id}/approve - Dismiss report (approve post)
  if (method === 'PUT' && path === '/admin/posts/{id}/approve') {
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return approvePost(pool, pathParams.id, userId);
  }

  // DELETE /admin/posts/{id} - Delete post
  if (method === 'DELETE' && path === '/admin/posts/{id}') {
    if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return deletePost(pool, pathParams.id, userId);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

async function getPosts(pool, query, userId) {
  const limit = Math.min(parseInt(query.limit) || 20, 50);
  const regionId = query.region;
  const spotId = query.spot_id;
  const lastPostId = query.last_post_id;

  // is_wanted_by_me: 認証ユーザーが「行きたい」を押したかどうか
  let sql = `SELECT sp.post_id, sp.user_id, sp.nickname, sp.spot_id, sp.event_id, sp.spot_name,
             sp.text, sp.image_url, sp.want_to_go_count, sp.region_id, sp.created_at,
             CASE WHEN uw.user_id IS NOT NULL THEN true ELSE false END AS is_wanted_by_me
             FROM spot_posts sp
             LEFT JOIN user_want_to_go uw ON uw.post_id = sp.post_id AND uw.user_id = $1
             WHERE 1=1`;
  const params = [userId || '00000000-0000-0000-0000-000000000000'];
  let idx = 2;

  if (regionId) {
    sql += ` AND sp.region_id = $${idx}`;
    params.push(regionId);
    idx++;
  }

  if (spotId) {
    sql += ` AND sp.spot_id = $${idx}`;
    params.push(spotId);
    idx++;
  }

  const eventId = query.event_id;
  if (eventId) {
    sql += ` AND sp.event_id = $${idx}`;
    params.push(eventId);
    idx++;
  }

  if (lastPostId) {
    sql += ` AND sp.created_at < (SELECT created_at FROM spot_posts WHERE post_id = $${idx})`;
    params.push(lastPostId);
    idx++;
  }

  sql += ` ORDER BY sp.created_at DESC LIMIT $${idx}`;
  params.push(limit);

  const result = await pool.query(sql, params);
  return success(200, { items: result.rows });
}

async function createPost(pool, body, userId) {
  const { nickname, spot_id, event_id, spot_name, text, image_url, video_url, thumbnail_url, media_type } = body;
  if (!text) return error(400, 'BAD_REQUEST', 'text is required');
  if (text.length > 100) return error(400, 'BAD_REQUEST', 'text must be 100 characters or less');
  if (!spot_id) return error(400, 'BAD_REQUEST', 'spot_id is required');
  if (!event_id) return error(400, 'BAD_REQUEST', 'event_id is required');

  // 発信権チェック（管理者はスキップ）
  const userTypeCheck = await pool.query(
    'SELECT account_type, auth_level FROM users WHERE user_id = $1',
    [userId]
  );
  const accountType = userTypeCheck.rows.length > 0 ? userTypeCheck.rows[0].account_type : 'consumer';
  const authLevel = userTypeCheck.rows.length > 0 ? userTypeCheck.rows[0].auth_level : 0;

  // 管理者(staff/auth_level>=8)は発信権不要
  if (accountType !== 'staff' && authLevel < 8) {
    const { posting_right_id } = body;

    // 事業者/メディアの場合: Daily Token OR posting_right_id
    if (accountType === 'business' || accountType === 'media') {
      if (posting_right_id) {
        // チェックイン連動発信権を使用（他社イベント）
        const rightCheck = await pool.query(
          `SELECT id, event_id, is_consumed, expires_at
           FROM posting_rights WHERE id = $1 AND user_id = $2`,
          [posting_right_id, userId]
        );
        if (rightCheck.rows.length === 0) {
          return error(403, 'POSTING_RIGHT_REQUIRED', '有効な発信権がありません');
        }
        const right = rightCheck.rows[0];
        if (right.is_consumed) {
          return error(403, 'POSTING_RIGHT_CONSUMED', 'この発信権は既に使用済みです');
        }
        if (new Date(right.expires_at) < new Date()) {
          return error(403, 'POSTING_RIGHT_EXPIRED', 'この発信権は有効期限切れです');
        }
      } else {
        // Daily Tokenを消費
        const maxPosts = accountType === 'media' ? 5 : 3;
        const tokenResult = await pool.query(
          `INSERT INTO daily_posting_tokens (user_id, token_date, max_posts)
           VALUES ($1, CURRENT_DATE, $2)
           ON CONFLICT (user_id, token_date) DO UPDATE SET user_id = $1
           RETURNING used_count, max_posts`,
          [userId, maxPosts]
        );
        const token = tokenResult.rows[0];
        if (token.used_count >= token.max_posts) {
          return error(403, 'DAILY_LIMIT_REACHED', '本日の投稿上限に達しました');
        }
      }
    } else {
      // 一般ユーザー: posting_right_id 必須
      if (!posting_right_id) {
        return error(403, 'POSTING_RIGHT_REQUIRED', '投稿には発信権が必要です。チェックインしてください。');
      }
      const rightCheck = await pool.query(
        `SELECT id, event_id, is_consumed, expires_at
         FROM posting_rights WHERE id = $1 AND user_id = $2`,
        [posting_right_id, userId]
      );
      if (rightCheck.rows.length === 0) {
        return error(403, 'POSTING_RIGHT_REQUIRED', '有効な発信権がありません');
      }
      const right = rightCheck.rows[0];
      if (right.is_consumed) {
        return error(403, 'POSTING_RIGHT_CONSUMED', 'この発信権は既に使用済みです');
      }
      if (new Date(right.expires_at) < new Date()) {
        return error(403, 'POSTING_RIGHT_EXPIRED', 'この発信権は有効期限切れです');
      }
    }
  }

  // ユーザー存在確認（FK制約対策）
  const userCheck = await pool.query(
    'SELECT user_id FROM users WHERE user_id = $1',
    [userId]
  );
  if (userCheck.rows.length === 0) {
    await pool.query(
      `INSERT INTO users (user_id, display_name, email, account_type, account_mode)
       VALUES ($1, $2, $3, 'consumer', 'personal')
       ON CONFLICT (user_id) DO NOTHING`,
      [userId, nickname || 'ユーザー', `${userId}@unregistered.local`]
    );
  }

  // イベント存在確認
  const eventCheck = await pool.query(
    'SELECT event_id FROM events WHERE event_id = $1',
    [event_id]
  );
  if (eventCheck.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Event not found');
  }

  // メディアタイプ判定
  const resolvedMediaType = media_type || (video_url ? 'video' : image_url ? 'image' : 'text');

  const result = await pool.query(
    `INSERT INTO spot_posts (user_id, nickname, spot_id, event_id, spot_name, text, image_url, video_url, thumbnail_url, media_type, region_id, created_at)
     VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, 'ehime', NOW())
     RETURNING post_id, user_id, nickname, spot_id, event_id, spot_name, text, image_url, video_url, thumbnail_url, media_type, want_to_go_count, region_id, created_at`,
    [userId, nickname || '', spot_id, event_id, spot_name || '', text, image_url || null, video_url || null, thumbnail_url || null, resolvedMediaType]
  );

  // 発信権/トークン消費
  if (accountType !== 'staff' && authLevel < 8) {
    if (body.posting_right_id) {
      await pool.query(
        `UPDATE posting_rights SET is_consumed = true, consumed_at = NOW(), post_id = $1
         WHERE id = $2`,
        [result.rows[0].post_id, body.posting_right_id]
      );
    } else if (accountType === 'business' || accountType === 'media') {
      // Daily Token消費
      await pool.query(
        `UPDATE daily_posting_tokens SET used_count = used_count + 1
         WHERE user_id = $1 AND token_date = CURRENT_DATE`,
        [userId]
      );
    }
  }

  return success(201, result.rows[0]);
}

async function toggleWantToGo(pool, postId, userId) {
  // 認証ユーザーがusersチE�Eブルに存在するか確認！EK制紁E��策！E
  const userCheck = await pool.query(
    'SELECT user_id FROM users WHERE user_id = $1',
    [userId]
  );
  if (userCheck.rows.length === 0) {
    await pool.query(
      `INSERT INTO users (user_id, display_name, email, account_type, account_mode)
       VALUES ($1, $2, $3, 'consumer', 'personal')
       ON CONFLICT (user_id) DO NOTHING`,
      [userId, 'ユーザー', `${userId}@unregistered.local`]
    );
  }

  // user_want_to_go チE�Eブルで管琁E��トリガーでspot_posts.want_to_go_countが�E動更新�E�E
  const existing = await pool.query(
    'SELECT user_id FROM user_want_to_go WHERE post_id = $1 AND user_id = $2',
    [postId, userId]
  );

  if (existing.rows.length > 0) {
    await pool.query('DELETE FROM user_want_to_go WHERE post_id = $1 AND user_id = $2', [postId, userId]);
    return success(200, { status: 'removed' });
  } else {
    await pool.query(
      'INSERT INTO user_want_to_go (user_id, post_id, created_at) VALUES ($1, $2, NOW())',
      [userId, postId]
    );
    return success(201, { status: 'added' });
  }
}

async function reportPost(pool, postId, body, userId) {
  const { reason } = body;

  // DBに通報を保存
  await pool.query(
    `INSERT INTO post_reports (post_id, reporter_user_id, reason, status)
     VALUES ($1, $2, $3, 'pending')`,
    [postId, userId, reason || '']
  );

  return success(200, { message: 'Report received' });
}

async function getFlaggedPosts(pool, requesterId) {
  // 認可: auth_level >= 3 (tenant_admin or operator)
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const result = await pool.query(
    `SELECT pr.id AS report_id, pr.post_id, pr.reporter_user_id, pr.reason, pr.status, pr.created_at,
            sp.text AS post_text, sp.nickname AS post_author, sp.spot_name
     FROM post_reports pr
     LEFT JOIN spot_posts sp ON sp.post_id = pr.post_id
     WHERE pr.status = 'pending'
     ORDER BY pr.created_at DESC
     LIMIT 50`
  );

  return success(200, { posts: result.rows });
}

async function recordView(pool, postId, userId) {
  // UNIQUE(post_id, user_id)制約で重複は自動拒否
  const result = await pool.query(
    `INSERT INTO post_views (post_id, user_id) VALUES ($1, $2)
     ON CONFLICT (post_id, user_id) DO NOTHING`,
    [postId, userId]
  );

  // 新規閲覧の場合のみview_countをインクリメント（rowCount=1なら新規INSERT成功）
  if (result.rowCount > 0) {
    await pool.query(
      'UPDATE spot_posts SET view_count = view_count + 1 WHERE post_id = $1',
      [postId]
    );
  }

  const countResult = await pool.query(
    'SELECT view_count FROM spot_posts WHERE post_id = $1', [postId]
  );
  const viewCount = countResult.rows.length > 0 ? countResult.rows[0].view_count : 0;

  return success(200, { view_count: viewCount });
}

async function approvePost(pool, postId, requesterId) {
  // 認可: auth_level >= 3
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const result = await pool.query(
    `UPDATE post_reports SET status = 'dismissed', reviewed_at = NOW()
     WHERE post_id = $1 AND status = 'pending'
     RETURNING id`,
    [postId]
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'No pending reports for this post');
  }

  return success(200, { message: '投稿を公開許可しました', dismissed_count: result.rows.length });
}

async function deletePost(pool, postId, requesterId) {
  // 認可: auth_level >= 3
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  // 通報を resolved に更新
  await pool.query(
    `UPDATE post_reports SET status = 'resolved', reviewed_at = NOW()
     WHERE post_id = $1 AND status = 'pending'`,
    [postId]
  );

  // 投稿を物理削除
  const result = await pool.query(
    'DELETE FROM spot_posts WHERE post_id = $1 RETURNING post_id',
    [postId]
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'Post not found');
  }

  return success(200, { message: '投稿を削除しました' });
}

exports.handler = wrapHandler(handler);
