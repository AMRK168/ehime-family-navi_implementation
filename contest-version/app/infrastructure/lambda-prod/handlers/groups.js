'use strict';

const { getPool } = require('./shared/db');
const { success, error, wrapHandler, getUserId, getUserEmail, parseBody } = require('./shared/response');

function generateInviteCode() {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  let code = '';
  for (let i = 0; i < 8; i++) {
    code += chars.charAt(Math.floor(Math.random() * chars.length));
  }
  return code;
}

async function handler(event) {
  const method = event.httpMethod;
  const path = event.resource;
  const pathParams = event.pathParameters || {};
  const userId = getUserId(event);
  const pool = getPool();

  if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');

  // GET /admin/groups - Get user's groups
  if (method === 'GET' && path === '/admin/groups') {
    return getUserGroups(pool, userId);
  }

  // POST /groups - Create group
  if (method === 'POST' && path === '/groups') {
    const body = parseBody(event);
    return createGroup(pool, body, userId);
  }

  // POST /groups/{id}/invite - Generate invite code
  if (method === 'POST' && path === '/groups/{id}/invite') {
    return generateInvite(pool, pathParams.id, userId);
  }

  // POST /groups/join - Join group by invite code
  if (method === 'POST' && path === '/groups/join') {
    const body = parseBody(event);
    return joinGroup(pool, body, userId);
  }

  // GET /groups/{id}/members - Get members
  if (method === 'GET' && path === '/groups/{id}/members') {
    return getMembers(pool, pathParams.id);
  }

  // GET /groups/{id}/messages - Get chat messages
  if (method === 'GET' && path === '/groups/{id}/messages') {
    const query = event.queryStringParameters || {};
    return getMessages(pool, pathParams.id, query, userId);
  }

  // POST /groups/{id}/messages - Send chat message
  if (method === 'POST' && path === '/groups/{id}/messages') {
    const body = parseBody(event);
    return sendMessage(pool, pathParams.id, body, userId);
  }

  // PUT /groups/{id}/messages/read - Mark messages as read
  if (method === 'PUT' && path === '/groups/{id}/messages/read') {
    const body = parseBody(event);
    return markRead(pool, pathParams.id, body, userId);
  }

  // GET /groups/{id}/messages/read-counts - Get read receipt counts
  if (method === 'GET' && path === '/groups/{id}/messages/read-counts') {
    return getReadCounts(pool, pathParams.id);
  }

  // PUT /groups/{id}/leave - Leave group
  if (method === 'PUT' && path === '/groups/{id}/leave') {
    return leaveGroup(pool, pathParams.id, userId);
  }

  // PUT /groups/{id}/rename
  if (method === 'PUT' && path === '/groups/{id}/rename') {
    const body = parseBody(event);
    return renameGroup(pool, pathParams.id, body.name);
  }

  // PUT /groups/{id}/archive
  if (method === 'PUT' && path === '/groups/{id}/archive') {
    return archiveGroup(pool, pathParams.id);
  }

  // PUT /groups/{id}/reactivate
  if (method === 'PUT' && path === '/groups/{id}/reactivate') {
    return reactivateGroup(pool, pathParams.id);
  }

  // DELETE /groups/{id}
  if (method === 'DELETE' && path === '/groups/{id}') {
    return deleteGroup(pool, pathParams.id, userId);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

// ユーザーがusersテーブルに存在しない場合に自動登録する共通関数
async function ensureUser(pool, userId) {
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
}

async function createGroup(pool, body, userId) {
  const { type, name } = body;
  if (!name || name.length < 1 || name.length > 50) {
    return error(400, 'BAD_REQUEST', 'Group name must be 1-50 characters');
  }

  await ensureUser(pool, userId);

  const inviteCode = generateInviteCode();
  const result = await pool.query(
    `INSERT INTO groups (type, name, admin_id, invite_code, status)
     VALUES ($1, $2, $3, $4, 'active')
     RETURNING group_id, type, name, admin_id, invite_code, status, created_at`,
    [type || 'family', name, userId, inviteCode]
  );

  // Add creator as owner member
  await pool.query(
    `INSERT INTO group_members (group_id, user_id, rank)
     VALUES ($1, $2, 'owner')`,
    [result.rows[0].group_id, userId]
  );

  return success(201, result.rows[0]);
}

async function generateInvite(pool, groupId, userId) {
  const code = generateInviteCode();
  await pool.query(
    'UPDATE groups SET invite_code = $1 WHERE group_id = $2',
    [code, groupId]
  );
  return success(201, { invite_code: code });
}

async function joinGroup(pool, body, userId) {
  const { invite_code } = body;
  if (!invite_code) return error(400, 'BAD_REQUEST', 'invite_code is required');

  await ensureUser(pool, userId);

  const group = await pool.query(
    "SELECT group_id FROM groups WHERE invite_code = $1 AND status = 'active'",
    [invite_code]
  );
  if (group.rows.length === 0) {
    return error(404, 'INVALID_INVITE', 'Invalid or expired invite code');
  }

  const groupId = group.rows[0].group_id;

  const existing = await pool.query(
    'SELECT user_id FROM group_members WHERE group_id = $1 AND user_id = $2',
    [groupId, userId]
  );
  if (existing.rows.length > 0) {
    return error(409, 'CONFLICT', 'Already a member');
  }

  await pool.query(
    `INSERT INTO group_members (group_id, user_id, rank) VALUES ($1, $2, 'member')`,
    [groupId, userId]
  );

  return success(200, { group_id: groupId });
}

async function getMembers(pool, groupId) {
  const result = await pool.query(
    `SELECT u.user_id as id, u.display_name, gm.rank, gm.joined_at
     FROM group_members gm
     JOIN users u ON u.user_id = gm.user_id
     WHERE gm.group_id = $1
     ORDER BY gm.joined_at ASC`,
    [groupId]
  );
  return success(200, { members: result.rows });
}

async function getMessages(pool, groupId, query, userId) {
  const limit = Math.min(parseInt(query.limit) || 50, 100);
  const before = query.before;
  const after = query.after;

  let sql = `SELECT cm.message_id, cm.sender_id, u.display_name AS sender_name,
             cm.content, cm.created_at AS timestamp
             FROM chat_messages cm
             LEFT JOIN users u ON u.user_id = cm.sender_id
             WHERE cm.group_id = $1`;
  const params = [groupId];
  let idx = 2;

  if (before) {
    sql += ` AND cm.created_at < (SELECT created_at FROM chat_messages WHERE message_id = $${idx})`;
    params.push(before);
    idx++;
  } else if (after) {
    sql += ` AND cm.created_at > (SELECT created_at FROM chat_messages WHERE message_id = $${idx})`;
    params.push(after);
    idx++;
  }

  const order = after ? 'ASC' : 'DESC';
  sql += ` ORDER BY cm.created_at ${order} LIMIT $${idx}`;
  params.push(limit);

  const result = await pool.query(sql, params);
  const items = after ? result.rows : result.rows.reverse();
  return success(200, { items });
}

async function sendMessage(pool, groupId, body, userId) {
  const { content } = body;
  if (!content || content.length > 2000) {
    return error(400, 'BAD_REQUEST', 'Message must be 1-2000 characters');
  }

  const result = await pool.query(
    `INSERT INTO chat_messages (group_id, sender_id, content, created_at)
     VALUES ($1, $2, $3, NOW())
     RETURNING message_id, created_at AS timestamp`,
    [groupId, userId, content]
  );

  return success(201, {
    message_id: result.rows[0].message_id,
    timestamp: result.rows[0].timestamp,
  });
}

async function leaveGroup(pool, groupId, userId) {
  await pool.query(
    'DELETE FROM group_members WHERE group_id = $1 AND user_id = $2',
    [groupId, userId]
  );
  return success(200, { message: 'Left group' });
}

async function renameGroup(pool, groupId, newName) {
  if (!newName || newName.length < 1 || newName.length > 50) {
    return error(400, 'BAD_REQUEST', 'Name must be 1-50 characters');
  }
  await pool.query('UPDATE groups SET name = $1 WHERE group_id = $2', [newName, groupId]);
  return success(200, { message: 'Renamed' });
}

async function archiveGroup(pool, groupId) {
  await pool.query("UPDATE groups SET status = 'archived' WHERE group_id = $1", [groupId]);
  return success(200, { message: 'Archived' });
}

async function reactivateGroup(pool, groupId) {
  await pool.query("UPDATE groups SET status = 'active' WHERE group_id = $1", [groupId]);
  return success(200, { message: 'Reactivated' });
}

async function deleteGroup(pool, groupId, userId) {
  const check = await pool.query(
    'SELECT admin_id FROM groups WHERE group_id = $1', [groupId]
  );
  if (check.rows.length === 0) return error(404, 'NOT_FOUND', 'Group not found');
  if (check.rows[0].admin_id !== userId) {
    return error(403, 'FORBIDDEN', 'Only owner can delete the group');
  }

  await pool.query('DELETE FROM chat_messages WHERE group_id = $1', [groupId]);
  await pool.query('DELETE FROM group_members WHERE group_id = $1', [groupId]);
  await pool.query('DELETE FROM groups WHERE group_id = $1', [groupId]);
  return success(200, { message: 'Deleted' });
}

async function markRead(pool, groupId, body, userId) {
  const { last_read_message_id } = body;
  if (!last_read_message_id) {
    return error(400, 'BAD_REQUEST', 'last_read_message_id is required');
  }

  await pool.query(
    `INSERT INTO read_receipts (group_id, user_id, last_read_message_id, read_at)
     VALUES ($1, $2, $3, NOW())
     ON CONFLICT (group_id, user_id)
     DO UPDATE SET last_read_message_id = $3, read_at = NOW()`,
    [groupId, userId, last_read_message_id]
  );

  const countResult = await pool.query(
    `SELECT COUNT(*) as read_count FROM read_receipts
     WHERE group_id = $1 AND last_read_message_id >= $2`,
    [groupId, last_read_message_id]
  );

  return success(200, { read_count: parseInt(countResult.rows[0].read_count) });
}

async function getReadCounts(pool, groupId) {
  const result = await pool.query(
    `SELECT last_read_message_id, COUNT(*) as read_count
     FROM read_receipts
     WHERE group_id = $1
     GROUP BY last_read_message_id`,
    [groupId]
  );

  const receipts = {};
  for (const row of result.rows) {
    receipts[row.last_read_message_id] = parseInt(row.read_count);
  }

  return success(200, { receipts });
}

async function getUserGroups(pool, userId) {
  const result = await pool.query(
    `SELECT g.group_id, g.type, g.name, g.admin_id, g.invite_code, g.status, g.created_at
     FROM groups g
     INNER JOIN group_members gm ON g.group_id = gm.group_id
     WHERE gm.user_id = $1 AND g.status = 'active'
     ORDER BY g.created_at DESC`,
    [userId]
  );

  const groups = await Promise.all(result.rows.map(async (g) => {
    const members = await pool.query(
      `SELECT gm.user_id, u.display_name, gm.rank
       FROM group_members gm
       LEFT JOIN users u ON u.user_id = gm.user_id
       WHERE gm.group_id = $1`,
      [g.group_id]
    );
    return {
      id: g.group_id,
      type: g.type,
      name: g.name,
      adminId: g.admin_id,
      inviteCode: g.invite_code,
      status: g.status,
      createdAt: g.created_at,
      members: members.rows.map(m => ({
        userId: m.user_id,
        displayName: m.display_name || '',
        rank: m.rank || 'member',
      })),
      memberCount: members.rows.length,
    };
  }));

  return success(200, { groups });
}

exports.handler = wrapHandler(handler);
