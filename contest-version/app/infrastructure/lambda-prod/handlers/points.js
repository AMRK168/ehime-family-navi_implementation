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

  // GET /points/balance
  if (method === 'GET' && path === '/points/balance') {
    return getBalance(pool, query.user_id || userId);
  }

  // POST /points/earn - Add points
  if (method === 'POST' && path === '/points/earn') {
    const body = parseBody(event);
    return addPoints(pool, body);
  }

  // POST /points/exchange - Deduct points
  if (method === 'POST' && path === '/points/exchange') {
    const body = parseBody(event);
    return exchangePoints(pool, body, userId);
  }

  // GET /points/exchanges - Available exchange rules (legacy path)
  if (method === 'GET' && path === '/points/exchanges') {
    return getExchangeRules(pool);
  }

  // GET /points/exchange-rules - Available exchange rules
  if (method === 'GET' && path === '/points/exchange-rules') {
    return getExchangeRules(pool);
  }

  // GET /points/tickets - User's tickets
  if (method === 'GET' && path === '/points/tickets') {
    return getTickets(pool, userId);
  }

  // GET /points/transactions - Transaction history
  if (method === 'GET' && path === '/points/transactions') {
    return getTransactions(pool, query.user_id || userId, query);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

async function getBalance(pool, userId) {
  const result = await pool.query(
    'SELECT balance FROM point_balances WHERE user_id = $1',
    [userId]
  );
  const balance = result.rows.length > 0 ? result.rows[0].balance : 0;
  return success(200, { balance: parseInt(balance) });
}

async function addPoints(pool, body) {
  const { user_id, amount, reason, transaction_type } = body;
  if (!user_id || !amount) return error(400, 'BAD_REQUEST', 'user_id and amount required');

  const pointsAmount = parseInt(amount);
  if (isNaN(pointsAmount) || pointsAmount <= 0) {
    return error(400, 'BAD_REQUEST', 'amount must be a positive integer');
  }
  if (pointsAmount > 10000) {
    return error(400, 'BAD_REQUEST', 'amount must be 10000 or less');
  }

  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    // user_idがusersチE�Eブルに存在するか確認！EK制紁E��策！E
    const userCheck = await client.query(
      'SELECT user_id FROM users WHERE user_id = $1',
      [user_id]
    );
    if (userCheck.rows.length === 0) {
      await client.query(
        `INSERT INTO users (user_id, display_name, email, account_type, account_mode)
         VALUES ($1, $2, $3, 'consumer', 'personal')
         ON CONFLICT (user_id) DO NOTHING`,
        [user_id, 'ユーザー', `${user_id}@unregistered.local`]
      );
    }

    // Upsert balance
    await client.query(
      `INSERT INTO point_balances (user_id, balance)
       VALUES ($1, $2)
       ON CONFLICT (user_id) DO UPDATE SET balance = LEAST(point_balances.balance + $2, 999999999)`,
      [user_id, pointsAmount]
    );

    // Record transaction
    await client.query(
      `INSERT INTO point_transactions (user_id, amount, reason, transaction_type)
       VALUES ($1, $2, $3, $4)`,
      [user_id, pointsAmount, reason || 'ポイント付与', transaction_type || 'earn']
    );

    await client.query('COMMIT');
    return success(200, { success: true });
  } catch (err) {
    await client.query('ROLLBACK');
    console.error('addPoints transaction error:', err);
    return error(500, 'POINT_ERROR', 'Point operation failed');
  } finally {
    client.release();
  }
}

async function exchangePoints(pool, body, userId) {
  const { exchange_id, user_id: bodyUserId, amount, reason, transaction_type, related_entity_id } = body;
  const targetUserId = bodyUserId || userId;

  // exchange_id ベースの交換（新フロー）
  if (exchange_id) {
    return exchangeByRule(pool, exchange_id, targetUserId);
  }

  // レガシー: amount直接指定の交換
  if (!targetUserId || !amount) return error(400, 'BAD_REQUEST', 'user_id and amount (or exchange_id) required');

  const cost = parseInt(amount);
  if (isNaN(cost) || cost <= 0) {
    return error(400, 'BAD_REQUEST', 'amount must be a positive integer');
  }
  if (cost > 100000) {
    return error(400, 'BAD_REQUEST', 'amount must be 100000 or less');
  }

  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    const userCheck = await client.query(
      'SELECT user_id FROM users WHERE user_id = $1', [targetUserId]
    );
    if (userCheck.rows.length === 0) {
      await client.query('ROLLBACK');
      return error(404, 'NOT_FOUND', 'User not found');
    }

    const result = await client.query(
      `UPDATE point_balances SET balance = balance - $1
       WHERE user_id = $2 AND balance >= $1
       RETURNING balance`,
      [cost, targetUserId]
    );

    if (result.rows.length === 0) {
      await client.query('ROLLBACK');
      return error(400, 'POINT_INSUFFICIENT_BALANCE', 'Not enough points');
    }

    await client.query(
      `INSERT INTO point_transactions (user_id, amount, reason, transaction_type, related_entity_id)
       VALUES ($1, $2, $3, $4, $5)`,
      [targetUserId, -cost, reason || 'ポイント交換', transaction_type || 'deduct', related_entity_id || null]
    );

    await client.query('COMMIT');
    return success(200, { new_balance: parseInt(result.rows[0].balance) });
  } catch (err) {
    await client.query('ROLLBACK');
    console.error('exchangePoints transaction error:', err);
    return error(500, 'POINT_ERROR', 'Point exchange failed');
  } finally {
    client.release();
  }
}

async function exchangeByRule(pool, exchangeId, userId) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');

    // 交換ルール取得
    const ruleResult = await client.query(
      'SELECT exchange_id, name, required_points, category FROM point_exchange_rules WHERE exchange_id = $1 AND is_active = true',
      [exchangeId]
    );
    if (ruleResult.rows.length === 0) {
      await client.query('ROLLBACK');
      return error(404, 'NOT_FOUND', 'Exchange rule not found or inactive');
    }
    const rule = ruleResult.rows[0];

    // 残高確認 & 減算
    const balResult = await client.query(
      `UPDATE point_balances SET balance = balance - $1
       WHERE user_id = $2 AND balance >= $1
       RETURNING balance`,
      [rule.required_points, userId]
    );
    if (balResult.rows.length === 0) {
      await client.query('ROLLBACK');
      return error(400, 'POINT_INSUFFICIENT_BALANCE', 'ポイントが不足しています');
    }

    // トランザクション記録
    await client.query(
      `INSERT INTO point_transactions (user_id, amount, reason, transaction_type, related_entity_id)
       VALUES ($1, $2, $3, 'exchange', $4)`,
      [userId, -rule.required_points, `交換: ${rule.name}`, rule.exchange_id]
    );

    // チケット発行
    const validUntil = new Date();
    validUntil.setDate(validUntil.getDate() + 30); // 30日間有効

    const ticketResult = await client.query(
      `INSERT INTO transport_tickets (user_id, name, points_cost, validity_type, region_id, valid_from, valid_until)
       VALUES ($1, $2, $3, 'day', 'ehime', NOW(), $4)
       RETURNING ticket_id, name, points_cost, valid_from, valid_until, is_used`,
      [userId, rule.name, rule.required_points, validUntil.toISOString()]
    );

    await client.query('COMMIT');

    return success(200, {
      message: '交換が完了しました',
      new_balance: parseInt(balResult.rows[0].balance),
      ticket: ticketResult.rows[0],
    });
  } catch (err) {
    await client.query('ROLLBACK');
    console.error('exchangeByRule error:', err);
    return error(500, 'POINT_ERROR', 'Point exchange failed');
  } finally {
    client.release();
  }
}

async function getTickets(pool, userId) {
  const result = await pool.query(
    `SELECT ticket_id, name, points_cost, validity_type, region_id, is_used, valid_from, valid_until, created_at
     FROM transport_tickets
     WHERE user_id = $1
     ORDER BY created_at DESC`,
    [userId]
  );
  return success(200, { tickets: result.rows });
}

async function getExchangeRules(pool) {
  const result = await pool.query(
    `SELECT exchange_id, name, required_points, category, is_active
     FROM point_exchange_rules WHERE is_active = true ORDER BY required_points ASC`
  );
  return success(200, { items: result.rows });
}

async function getTransactions(pool, userId, query) {
  const page = parseInt(query.page) || 1;
  const perPage = 20;
  const offset = (page - 1) * perPage;

  const result = await pool.query(
    `SELECT id, user_id, amount, reason, transaction_type, related_entity_id, created_at
     FROM point_transactions
     WHERE user_id = $1
     ORDER BY created_at DESC
     LIMIT $2 OFFSET $3`,
    [userId, perPage, offset]
  );

  return success(200, { items: result.rows });
}

exports.handler = wrapHandler(handler);
