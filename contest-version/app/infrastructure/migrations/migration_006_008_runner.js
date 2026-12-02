'use strict';

/**
 * Migration Runner: 006, 007, 008
 * Lambda上で実行し、RDS PostgreSQLにマイグレーションSQLを流す。
 */

const fs = require('fs');
const path = require('path');
const { Pool } = require('pg');

exports.handler = async (event) => {
  const pool = new Pool({
    host: process.env.DB_HOST,
    port: 5432,
    database: process.env.DB_NAME || 'ehime_navi',
    user: 'ehime_navi_admin',
    password: process.env.DB_PASSWORD,
    ssl: { rejectUnauthorized: false },
    max: 1,
    connectionTimeoutMillis: 10000,
  });

  const results = [];

  try {
    const client = await pool.connect();

    // 実行するマイグレーションファイル（順序通り）
    const migrations = ['006.sql', '007.sql', '008.sql', '009_reviewer_user.sql'];

    for (const file of migrations) {
      const filePath = path.join(__dirname, file);

      if (!fs.existsSync(filePath)) {
        results.push({ file, status: 'skipped', reason: 'File not found' });
        continue;
      }

      const sql = fs.readFileSync(filePath, 'utf8');

      try {
        const res = await client.query(sql);
        results.push({
          file,
          status: 'success',
          rows: res.rows || [],
          rowCount: res.rowCount,
        });
      } catch (err) {
        results.push({
          file,
          status: 'error',
          error: err.message,
        });
        // エラーが出ても次のマイグレーションに進む（べき等性があるため）
      }
    }

    client.release();
  } catch (err) {
    results.push({ status: 'connection_error', error: err.message });
  } finally {
    await pool.end();
  }

  return {
    statusCode: 200,
    body: JSON.stringify({
      message: 'Migration 006-008 complete',
      results,
      timestamp: new Date().toISOString(),
    }),
  };
};
