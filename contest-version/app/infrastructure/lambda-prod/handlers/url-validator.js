'use strict';

/**
 * URL適格性判定バッチ
 * 
 * EventBridge Scheduler で1日2回（5:00, 17:00 JST）実行。
 * event_sources テーブルの status='pending' のURLをフェッチし、
 * Bedrock Claude でイベント一覧ページとしての適格性を判定する。
 * 
 * 結果:
 * - APPROVED → status='active', is_active=true
 * - REJECTED → status='rejected', is_active=false, rejection_reason記録
 */

const https = require('https');
const http = require('http');
const { getPool } = require('./shared/db');
const { success, error } = require('./shared/response');

// Bedrock Claude 呼び出し用
const BEDROCK_REGION = process.env.REGION || 'ap-northeast-1';
const BEDROCK_MODEL_ID = 'anthropic.claude-3-haiku-20240307-v1:0';

async function handler(event) {
  const pool = getPool();

  try {
    // pending状態のURLを取得
    const pending = await pool.query(
      `SELECT source_id, url, name, source_type
       FROM event_sources WHERE status = 'pending'`
    );

    if (pending.rows.length === 0) {
      return success(200, { message: 'No pending URLs to validate', validated: 0 });
    }

    const results = [];

    for (const source of pending.rows) {
      try {
        // URLをフェッチしてHTML先頭3000文字を取得
        const html = await fetchUrl(source.url);
        const htmlSnippet = html.substring(0, 3000);

        // Bedrock Claude で適格性判定
        const verdict = await judgeUrlEligibility(source.url, htmlSnippet);

        if (verdict.decision === 'APPROVED') {
          await pool.query(
            `UPDATE event_sources
             SET status = 'active', is_active = true, reviewed_at = NOW(),
                 rejection_reason = NULL
             WHERE source_id = $1`,
            [source.source_id]
          );
          results.push({ name: source.name, status: 'approved' });
        } else {
          await pool.query(
            `UPDATE event_sources
             SET status = 'rejected', is_active = false, reviewed_at = NOW(),
                 rejection_reason = $1
             WHERE source_id = $2`,
            [verdict.reason, source.source_id]
          );
          results.push({ name: source.name, status: 'rejected', reason: verdict.reason });
        }
      } catch (srcErr) {
        // フェッチ失敗等はエラーとして記録（再試行対象のためpendingのまま）
        await pool.query(
          `UPDATE event_sources
           SET error_message = $1, last_scraped_at = NOW()
           WHERE source_id = $2`,
          [srcErr.message, source.source_id]
        );
        results.push({ name: source.name, status: 'error', error: srcErr.message });
      }
    }

    return success(200, {
      message: `URL validation complete. ${results.length} URLs processed.`,
      results,
    });
  } catch (err) {
    console.error('URL Validator error:', err);
    return error(500, 'VALIDATOR_ERROR', err.message);
  }
}

/**
 * Bedrock Claude を呼び出してURL適格性を判定
 */
async function judgeUrlEligibility(url, htmlSnippet) {
  const prompt = `あなたは愛媛県の行政イベント情報システムのURL審査官です。
以下のHTMLページが「イベント一覧ページ」として適格かを厳格に判定してください。

【適格条件（全て満たすこと）】
1. 行政機関または公認観光協会の公式ドメインである
2. ページの主目的がイベント・催事の一覧表示である
3. 個別イベントがリスト形式で表示されている
4. 各イベントにタイトルと日時（または開催期間）が併記されている
5. ナビゲーション、ニュース、お知らせ等の非イベント情報が主体ではない

【判定基準】
- 迷った場合は必ず REJECTED とすること（安全側に倒す）
- 観光スポット紹介ページはイベント一覧ではない
- トップページや複合コンテンツページは不適格

【出力形式】JSON のみ出力すること:
{"decision": "APPROVED" or "REJECTED", "reason": "理由を1行で"}

URL: ${url}
HTMLの先頭3000文字:
${htmlSnippet}`;

  const response = await invokeBedrock(prompt);
  
  try {
    // JSONを抽出
    const jsonMatch = response.match(/\{[\s\S]*?\}/);
    if (jsonMatch) {
      return JSON.parse(jsonMatch[0]);
    }
  } catch (e) {
    // パース失敗時は安全側
  }
  
  return { decision: 'REJECTED', reason: 'AI判定結果のパースに失敗（安全側で拒否）' };
}

/**
 * AWS Bedrock Claude を呼び出す
 */
async function invokeBedrock(prompt) {
  const { BedrockRuntimeClient, InvokeModelCommand } = require('@aws-sdk/client-bedrock-runtime');
  
  const client = new BedrockRuntimeClient({ region: BEDROCK_REGION });
  
  const payload = {
    anthropic_version: 'bedrock-2023-05-31',
    max_tokens: 200,
    messages: [
      { role: 'user', content: prompt }
    ],
    temperature: 0,
  };

  const command = new InvokeModelCommand({
    modelId: BEDROCK_MODEL_ID,
    contentType: 'application/json',
    accept: 'application/json',
    body: JSON.stringify(payload),
  });

  const response = await client.send(command);
  const responseBody = JSON.parse(new TextDecoder().decode(response.body));
  
  return responseBody.content[0].text;
}

/**
 * URLからHTMLを取得する
 */
function fetchUrl(url) {
  return new Promise((resolve, reject) => {
    const protocol = url.startsWith('https') ? https : http;
    const req = protocol.get(url, { timeout: 15000 }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        return fetchUrl(res.headers.location).then(resolve).catch(reject);
      }
      if (res.statusCode !== 200) {
        return reject(new Error(`HTTP ${res.statusCode} for ${url}`));
      }
      let data = '';
      res.setEncoding('utf8');
      res.on('data', (chunk) => { data += chunk; });
      res.on('end', () => resolve(data));
    });
    req.on('error', reject);
    req.on('timeout', () => { req.destroy(); reject(new Error('Timeout')); });
  });
}

exports.handler = handler;
