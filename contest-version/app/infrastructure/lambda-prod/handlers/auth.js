'use strict';

const AWS = require('aws-sdk');
const { getPool } = require('./shared/db');
const { success, error, wrapHandler, parseBody } = require('./shared/response');

const cognito = new AWS.CognitoIdentityServiceProvider({ region: 'ap-northeast-1' });
const USER_POOL_ID = process.env.USER_POOL_ID || 'ap-northeast-1_cHzQDTDCB';
const CLIENT_ID = process.env.USER_POOL_CLIENT_ID || '3c6es3qtkf2t0sgujebnrf78vs';

async function handler(event) {
  const method = event.httpMethod;
  const path = event.resource;
  const body = parseBody(event);

  // POST /auth/register
  if (method === 'POST' && path === '/auth/register') {
    return register(body);
  }

  // POST /auth/login
  if (method === 'POST' && path === '/auth/login') {
    return login(body);
  }

  // POST /auth/refresh
  if (method === 'POST' && path === '/auth/refresh') {
    return refresh(body);
  }

  // POST /auth/logout
  if (method === 'POST' && path === '/auth/logout') {
    return logout(body);
  }

  // PUT /users/settings - Update user settings
  if (method === 'PUT' && path === '/users/settings') {
    const authUserId = event.requestContext && event.requestContext.authorizer
      ? event.requestContext.authorizer.claims.sub : null;
    if (!authUserId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return updateSettings(body, authUserId);
  }

  // GET /users/settings - Get user settings
  if (method === 'GET' && path === '/users/settings') {
    const authUserId = event.requestContext && event.requestContext.authorizer
      ? event.requestContext.authorizer.claims.sub : null;
    if (!authUserId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    const query = event.queryStringParameters || {};
    return getSettings(query.user_id || authUserId);
  }

  // PUT /users/profile - Update user profile
  if (method === 'PUT' && path === '/users/profile') {
    const authUserId = event.requestContext && event.requestContext.authorizer
      ? event.requestContext.authorizer.claims.sub : null;
    if (!authUserId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return updateProfile(body, authUserId);
  }

  // PUT /users/notification-settings → notifications.js に統合済み。互換性のためリダイレクト
  if (method === 'PUT' && path === '/users/notification-settings') {
    const authUserId = event.requestContext && event.requestContext.authorizer
      ? event.requestContext.authorizer.claims.sub : null;
    if (!authUserId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    // notifications.js の updateNotificationSettings と同じテーブルを操作するため
    // ここでは簡易的に同じ処理を維持（将来削除予定）
    return updateNotificationSettings(body, authUserId);
  }

  // GET /admin/users/search - Search users by nickname
  if (method === 'GET' && path === '/admin/users/search') {
    const authUserId = event.requestContext && event.requestContext.authorizer
      ? event.requestContext.authorizer.claims.sub : null;
    if (!authUserId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    const query = event.queryStringParameters || {};
    return searchUsers(getPool(), query.q || '', authUserId);
  }

  // PUT /admin/users/{id}/suspend - Suspend user
  if (method === 'PUT' && path === '/admin/users/{id}/suspend') {
    const authUserId = event.requestContext && event.requestContext.authorizer
      ? event.requestContext.authorizer.claims.sub : null;
    if (!authUserId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    const targetId = (event.pathParameters || {}).id;
    return suspendUser(getPool(), targetId, authUserId);
  }

  // DELETE /users/account - Delete own account
  if (method === 'DELETE' && path === '/users/account') {
    const authUserId = event.requestContext && event.requestContext.authorizer
      ? event.requestContext.authorizer.claims.sub : null;
    if (!authUserId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return deleteAccount(getPool(), authUserId);
  }

  // GET /users/profile/preferences - Get user preferences
  if (method === 'GET' && path === '/users/profile/preferences') {
    const authUserId = event.requestContext && event.requestContext.authorizer
      ? event.requestContext.authorizer.claims.sub : null;
    if (!authUserId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return getUserPreferences(getPool(), authUserId);
  }

  // PUT /users/profile/preferences - Save user preferences
  if (method === 'PUT' && path === '/users/profile/preferences') {
    const authUserId = event.requestContext && event.requestContext.authorizer
      ? event.requestContext.authorizer.claims.sub : null;
    if (!authUserId) return error(401, 'UNAUTHORIZED', 'Authentication required');
    return saveUserPreferences(getPool(), body, authUserId);
  }

  // GET /recommendations - AI personalized recommendations
  if (method === 'GET' && path === '/recommendations') {
    const authUserId = event.requestContext && event.requestContext.authorizer
      ? event.requestContext.authorizer.claims.sub : null;
    return getRecommendations(getPool(), authUserId);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

async function register(body) {
  const { email, password, display_name, region } = body;
  if (!email || !password || !display_name) {
    return error(400, 'BAD_REQUEST', 'email, password, and display_name are required');
  }

  try {
    // Create user in Cognito
    const signUpParams = {
      ClientId: CLIENT_ID,
      Username: email,
      Password: password,
      UserAttributes: [
        { Name: 'email', Value: email },
      ],
    };
    const cognitoResult = await cognito.signUp(signUpParams).promise();
    const cognitoUserId = cognitoResult.UserSub;

    // Create user in DB
    const pool = getPool();
    await pool.query(
      `INSERT INTO users (user_id, email, display_name, account_type, account_mode, created_at)
       VALUES ($1, $2, $3, 'consumer', 'personal', NOW())`,
      [cognitoUserId, email, display_name]
    );

    return success(201, {
      user_id: cognitoUserId,
      message: 'Registration successful. Please verify your email.',
    });
  } catch (err) {
    if (err.code === 'UsernameExistsException') {
      return error(409, 'USER_EXISTS', 'An account with this email already exists');
    }
    if (err.code === 'InvalidPasswordException') {
      return error(400, 'INVALID_PASSWORD', err.message);
    }
    console.error('Register error:', err);
    return error(500, 'REGISTER_ERROR', 'Registration failed');
  }
}

async function login(body) {
  const { email, password } = body;
  if (!email || !password) {
    return error(400, 'BAD_REQUEST', 'email and password are required');
  }

  try {
    const params = {
      AuthFlow: 'USER_PASSWORD_AUTH',
      ClientId: CLIENT_ID,
      AuthParameters: {
        USERNAME: email,
        PASSWORD: password,
      },
    };
    const result = await cognito.initiateAuth(params).promise();
    const auth = result.AuthenticationResult;

    return success(200, {
      access_token: auth.AccessToken,
      id_token: auth.IdToken,
      refresh_token: auth.RefreshToken,
      expires_in: auth.ExpiresIn,
    });
  } catch (err) {
    if (err.code === 'NotAuthorizedException') {
      return error(401, 'INVALID_CREDENTIALS', 'Invalid email or password');
    }
    if (err.code === 'UserNotConfirmedException') {
      return error(403, 'NOT_CONFIRMED', 'Please verify your email first');
    }
    console.error('Login error:', err);
    return error(500, 'LOGIN_ERROR', 'Login failed');
  }
}

async function refresh(body) {
  const { refresh_token } = body;
  if (!refresh_token) {
    return error(400, 'BAD_REQUEST', 'refresh_token is required');
  }

  try {
    const params = {
      AuthFlow: 'REFRESH_TOKEN_AUTH',
      ClientId: CLIENT_ID,
      AuthParameters: {
        REFRESH_TOKEN: refresh_token,
      },
    };
    const result = await cognito.initiateAuth(params).promise();
    const auth = result.AuthenticationResult;

    return success(200, {
      access_token: auth.AccessToken,
      id_token: auth.IdToken,
      expires_in: auth.ExpiresIn,
    });
  } catch (err) {
    if (err.code === 'NotAuthorizedException') {
      return error(401, 'INVALID_TOKEN', 'Refresh token is invalid or expired');
    }
    console.error('Refresh error:', err);
    return error(500, 'REFRESH_ERROR', 'Token refresh failed');
  }
}

async function logout(body) {
  const token = body.access_token || body.refresh_token;
  if (!token) {
    return error(400, 'BAD_REQUEST', 'access_token or refresh_token is required');
  }

  try {
    await cognito.globalSignOut({ AccessToken: token }).promise();
    return success(200, { message: 'Logged out successfully' });
  } catch (err) {
    // ト�Eクンが無効でもローカルセチE��ョンクリアは成功とする
    console.error('Logout error:', err);
    return success(200, { message: 'Logged out (server session may still exist)' });
  }
}

exports.handler = wrapHandler(handler);

// ══════════════════════════════════════════════════════════════╁E
// User Settings & Profile endpoints
// ══════════════════════════════════════════════════════════════╁E

async function updateSettings(body, userId) {
  const pool = getPool();

  // 認証ユーザーがusersチE�Eブルに存在するか確認！EK制紁E��策！E
  const userExists = await pool.query(
    'SELECT user_id FROM users WHERE user_id = $1', [userId]
  );
  if (userExists.rows.length === 0) {
    await pool.query(
      `INSERT INTO users (user_id, display_name, email, account_type, account_mode)
       VALUES ($1, $2, $3, 'consumer', 'personal')
       ON CONFLICT (user_id) DO NOTHING`,
      [userId, body.nickname || 'ユーザー', `${userId}@unregistered.local`]
    );
  }

  const fields = [];
  const params = [];
  let idx = 1;

  const allowedFields = ['nickname', 'region', 'color_theme', 'brightness',
    'default_checkin_method', 'recommendation_frequency'];

  for (const field of allowedFields) {
    if (body[field] !== undefined) {
      fields.push(`${field} = $${idx}`);
      params.push(body[field]);
      idx++;
    }
  }

  if (fields.length === 0) {
    return error(400, 'BAD_REQUEST', 'No fields to update');
  }

  params.push(userId);

  // Upsert into user_settings
  const existsCheck = await pool.query(
    'SELECT user_id FROM user_settings WHERE user_id = $1', [userId]
  );

  if (existsCheck.rows.length === 0) {
    // Insert with defaults
    await pool.query(
      `INSERT INTO user_settings (user_id, nickname, region) VALUES ($1, $2, $3)`,
      [userId, body.nickname || '', body.region || '']
    );
  } else {
    const sql = `UPDATE user_settings SET ${fields.join(', ')}, updated_at = NOW() WHERE user_id = $${idx}`;
    await pool.query(sql, params);
  }

  return success(200, { message: 'Settings updated' });
}

async function getSettings(userId) {
  const pool = getPool();
  const result = await pool.query(
    'SELECT nickname, region, color_theme, brightness, default_checkin_method, recommendation_frequency, updated_at FROM user_settings WHERE user_id = $1', [userId]
  );

  if (result.rows.length === 0) {
    return success(200, { nickname: '', region: '', recommendation_frequency: 'weekly' });
  }

  return success(200, result.rows[0]);
}

async function updateProfile(body, userId) {
  const pool = getPool();
  const { display_name, bio, show_posts_to_others } = body;

  // 認証ユーザーがusersチE�Eブルに存在するか確認！EK制紁E��策！E
  const userExists = await pool.query(
    'SELECT user_id FROM users WHERE user_id = $1', [userId]
  );
  if (userExists.rows.length === 0) {
    await pool.query(
      `INSERT INTO users (user_id, display_name, email, account_type, account_mode)
       VALUES ($1, $2, $3, 'consumer', 'personal')
       ON CONFLICT (user_id) DO NOTHING`,
      [userId, display_name || 'ユーザー', `${userId}@unregistered.local`]
    );
  }

  // Update users table display_name
  if (display_name) {
    await pool.query(
      'UPDATE users SET display_name = $1, updated_at = NOW() WHERE user_id = $2',
      [display_name, userId]
    );
  }

  // Upsert user_profiles
  const existsCheck = await pool.query(
    'SELECT profile_id FROM user_profiles WHERE user_id = $1', [userId]
  );

  if (existsCheck.rows.length === 0) {
    await pool.query(
      `INSERT INTO user_profiles (user_id, account_mode, display_name, bio, show_posts_to_others)
       VALUES ($1, 'personal', $2, $3, $4)`,
      [userId, display_name || '', bio || '', show_posts_to_others !== false]
    );
  } else {
    const fields = [];
    const params = [];
    let idx = 1;

    if (display_name !== undefined) { fields.push(`display_name = $${idx}`); params.push(display_name); idx++; }
    if (bio !== undefined) { fields.push(`bio = $${idx}`); params.push(bio); idx++; }
    if (show_posts_to_others !== undefined) { fields.push(`show_posts_to_others = $${idx}`); params.push(show_posts_to_others); idx++; }

    if (fields.length > 0) {
      params.push(userId);
      await pool.query(
        `UPDATE user_profiles SET ${fields.join(', ')}, updated_at = NOW() WHERE user_id = $${idx}`,
        params
      );
    }
  }

  return success(200, { message: 'Profile updated' });
}

async function updateNotificationSettings(body, userId) {
  const pool = getPool();
  const { frequency, day_of_week, time_slot } = body;

  // 認証ユーザーがusersチE�Eブルに存在するか確認！EK制紁E��策！E
  const userExists = await pool.query(
    'SELECT user_id FROM users WHERE user_id = $1', [userId]
  );
  if (userExists.rows.length === 0) {
    await pool.query(
      `INSERT INTO users (user_id, display_name, email, account_type, account_mode)
       VALUES ($1, $2, $3, 'consumer', 'personal')
       ON CONFLICT (user_id) DO NOTHING`,
      [userId, 'ユーザー', `${userId}@unregistered.local`]
    );
  }

  // Upsert notification_settings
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

// ═══════════════════════════════════════════════════════════════
// Admin: User Management endpoints
// ═══════════════════════════════════════════════════════════════

async function searchUsers(pool, query, requesterId) {
  if (!query || query.length < 1) {
    return error(400, 'BAD_REQUEST', 'Search query is required (min 1 char)');
  }

  // 認可: auth_level >= 3 (tenant_admin) のみ
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  const result = await pool.query(
    `SELECT user_id, display_name, account_type, auth_level, created_at
     FROM users
     WHERE display_name ILIKE '%' || $1 || '%'
     LIMIT 20`,
    [query]
  );

  return success(200, { users: result.rows });
}

async function suspendUser(pool, targetUserId, requesterId) {
  if (!targetUserId) {
    return error(400, 'BAD_REQUEST', 'Target user_id is required');
  }

  // 認可: auth_level >= 3 (tenant_admin) のみ
  const requester = await pool.query(
    'SELECT auth_level FROM users WHERE user_id = $1', [requesterId]
  );
  if (requester.rows.length === 0 || requester.rows[0].auth_level < 3) {
    return error(403, 'FORBIDDEN', 'Insufficient permissions');
  }

  // 自分自身の停止を防止
  if (targetUserId === requesterId) {
    return error(400, 'BAD_REQUEST', 'Cannot suspend yourself');
  }

  const result = await pool.query(
    `UPDATE users SET account_type = 'suspended', updated_at = NOW()
     WHERE user_id = $1 RETURNING user_id, display_name`,
    [targetUserId]
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', 'User not found');
  }

  return success(200, { message: 'User suspended', user: result.rows[0] });
}

// ═══════════════════════════════════════════════════════════════
// Account Deletion
// ═══════════════════════════════════════════════════════════════

async function deleteAccount(pool, userId) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    // 関連データの匿名化・削除
    await client.query('DELETE FROM user_settings WHERE user_id = $1', [userId]);
    await client.query('DELETE FROM user_profiles WHERE user_id = $1', [userId]);
    await client.query('DELETE FROM notification_settings WHERE user_id = $1', [userId]);
    await client.query('DELETE FROM notification_schedules WHERE user_id = $1', [userId]);

    // usersテーブルを匿名化（FK参照があるため物理削除は不可）
    await client.query(
      `UPDATE users SET display_name = '削除済みユーザー', 
       email = $1, account_type = 'deleted', updated_at = NOW()
       WHERE user_id = $2`,
      [`deleted_${userId}@deleted.local`, userId]
    );

    // Cognitoからユーザー削除
    try {
      await cognito.adminDeleteUser({
        UserPoolId: USER_POOL_ID,
        Username: userId,
      }).promise();
    } catch (cognitoErr) {
      // Cognitoユーザーが見つからない場合も続行
      console.warn('Cognito delete failed (may not exist):', cognitoErr.message);
    }

    await client.query('COMMIT');
    return success(200, { message: 'Account deleted successfully' });
  } catch (err) {
    await client.query('ROLLBACK');
    console.error('deleteAccount error:', err);
    return error(500, 'DELETE_ERROR', 'Account deletion failed');
  } finally {
    client.release();
  }
}

// ═══════════════════════════════════════════════════════════════
// User Preferences & Recommendations
// ═══════════════════════════════════════════════════════════════

async function getUserPreferences(pool, userId) {
  const result = await pool.query(
    'SELECT family_members, address, interests, updated_at FROM user_preferences WHERE user_id = $1',
    [userId]
  );

  if (result.rows.length === 0) {
    return success(200, { family_members: [], address: null, interests: [] });
  }

  return success(200, result.rows[0]);
}

async function saveUserPreferences(pool, body, userId) {
  const { family_members, address, interests } = body;

  await pool.query(
    `INSERT INTO user_preferences (user_id, family_members, address, interests, updated_at)
     VALUES ($1, $2, $3, $4, NOW())
     ON CONFLICT (user_id) DO UPDATE SET
       family_members = $2, address = $3, interests = $4, updated_at = NOW()`,
    [
      userId,
      JSON.stringify(family_members || []),
      address || null,
      interests || [],
    ]
  );

  return success(200, { message: 'Preferences saved' });
}

async function getRecommendations(pool, userId) {
  // ユーザーのプリファレンスを取得
  let prefs = null;
  if (userId) {
    const prefResult = await pool.query(
      'SELECT family_members, address, interests FROM user_preferences WHERE user_id = $1',
      [userId]
    );
    if (prefResult.rows.length > 0) {
      prefs = prefResult.rows[0];
    }
  }

  // プリファレンスがある場合: パーソナライズおすすめ
  if (prefs && (prefs.interests?.length > 0 || prefs.address)) {
    let sql = `SELECT event_id AS id, title, description, category, sponsor_id,
               requires_reservation, date_time, latitude, longitude, address,
               image_url, reservation_url
               FROM events WHERE date_time >= NOW()`;
    const params = [];
    let idx = 1;

    // 興味カテゴリでフィルタ
    if (prefs.interests && prefs.interests.length > 0) {
      sql += ` AND category = ANY($${idx})`;
      params.push(prefs.interests);
      idx++;
    }

    sql += ' ORDER BY date_time ASC LIMIT 5';

    const result = await pool.query(sql, params);

    if (result.rows.length > 0) {
      return success(200, {
        events: result.rows,
        is_personalized: true,
      });
    }
  }

  // フォールバック: 新着5件
  const fallback = await pool.query(
    `SELECT event_id AS id, title, description, category, sponsor_id,
     requires_reservation, date_time, latitude, longitude, address,
     image_url, reservation_url
     FROM events ORDER BY date_time DESC LIMIT 5`
  );

  return success(200, {
    events: fallback.rows,
    is_personalized: false,
  });
}
