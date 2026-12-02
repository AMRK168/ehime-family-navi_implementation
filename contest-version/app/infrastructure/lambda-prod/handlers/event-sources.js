'use strict';

const https = require('https');
const http = require('http');
const { getPool } = require('./shared/db');
const { success, error, wrapHandler, requireAuthLevel, parseBody } = require('./shared/response');

// Bedrock Claude 呼び出し用
const BEDROCK_REGION = process.env.REGION || 'ap-northeast-1';
const BEDROCK_MODEL_ID = 'anthropic.claude-3-haiku-20240307-v1:0';

/**
 * URL validation: must be http:// or https:// followed by at least one character
 */
function isValidUrl(url) {
  return /^https?:\/\/.+/.test(url);
}

/**
 * Name validation: non-empty after trim, max 200 chars
 */
function isValidName(name) {
  if (!name || typeof name !== 'string') return false;
  const trimmed = name.trim();
  return trimmed.length > 0 && trimmed.length <= 200;
}

/**
 * Source type validation
 */
function isValidSourceType(sourceType) {
  return sourceType === 'html_link_list' || sourceType === 'html_scrape';
}

async function handler(event) {
  // Auth check: require auth_level >= 3 for all operations
  const authError = requireAuthLevel(event, 3);
  if (authError) return authError;

  const method = event.httpMethod;
  const path = event.resource;
  const pathParams = event.pathParameters || {};
  const pool = getPool();

  // GET /admin/event-sources → listSources
  if (method === 'GET' && path === '/admin/event-sources') {
    const tenantId = (event.queryStringParameters || {}).tenant_id || null;
    return listSources(pool, tenantId);
  }

  // POST /admin/event-sources → createSource
  if (method === 'POST' && path === '/admin/event-sources') {
    const body = parseBody(event);
    return createSource(pool, body);
  }

  // PUT /admin/event-sources/{id} → updateSource
  if (method === 'PUT' && path === '/admin/event-sources/{id}') {
    const body = parseBody(event);
    return updateSource(pool, pathParams.id, body);
  }

  // DELETE /admin/event-sources/{id} → deleteSource
  if (method === 'DELETE' && path === '/admin/event-sources/{id}') {
    return deleteSource(pool, pathParams.id);
  }

  // PUT /admin/event-sources/{id}/toggle → toggleActive
  if (method === 'PUT' && path === '/admin/event-sources/{id}/toggle') {
    return toggleActive(pool, pathParams.id);
  }

  // POST /admin/event-sources/{id}/validate → immediateValidation
  if (method === 'POST' && path === '/admin/event-sources/{id}/validate') {
    return immediateValidation(pool, pathParams.id);
  }

  // POST /admin/event-sources/{id}/test-scrape → testScrape
  if (method === 'POST' && path === '/admin/event-sources/{id}/test-scrape') {
    return testScrape(pool, pathParams.id);
  }

  // POST /admin/event-sources/{id}/override → overrideSource (auth_level >= 8)
  if (method === 'POST' && path === '/admin/event-sources/{id}/override') {
    const overrideAuth = requireAuthLevel(event, 8);
    if (overrideAuth) return overrideAuth;
    return overrideSource(pool, pathParams.id, event);
  }

  // POST /admin/event-sources/{id}/revalidate → revalidateSource
  if (method === 'POST' && path === '/admin/event-sources/{id}/revalidate') {
    return revalidateSource(pool, pathParams.id);
  }

  // POST /admin/event-sources/bulk-toggle → bulkToggle
  if (method === 'POST' && path === '/admin/event-sources/bulk-toggle') {
    const bulkAuth = requireAuthLevel(event, 8);
    if (bulkAuth) return bulkAuth;
    const body = parseBody(event);
    return bulkToggle(pool, body);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

/**
 * List all event sources ordered by created_at DESC, optionally filtered by tenant_id
 */
async function listSources(pool, tenantId) {
  let query = 'SELECT * FROM event_sources';
  const params = [];
  if (tenantId) {
    query += ' WHERE tenant_id = $1';
    params.push(tenantId);
  }
  query += ' ORDER BY created_at DESC';
  const result = await pool.query(query, params);
  return success(200, { sources: result.rows });
}

/**
 * Create a new event source with validation
 */
async function createSource(pool, body) {
  const { name, url, source_type } = body;

  // Validate name
  if (!isValidName(name)) {
    return error(400, 'VALIDATION_ERROR', '名前は必須で200文字以内で入力してください');
  }

  // Validate URL
  if (!url || !isValidUrl(url)) {
    return error(400, 'VALIDATION_ERROR', '有効なHTTPまたはHTTPS URLを入力してください');
  }

  // Validate source_type
  if (!isValidSourceType(source_type)) {
    return error(400, 'VALIDATION_ERROR', 'source_typeはhtml_link_listまたはhtml_scrapeを指定してください');
  }

  // Check for duplicate URL
  const dupCheck = await pool.query(
    'SELECT source_id FROM event_sources WHERE url = $1',
    [url]
  );
  if (dupCheck.rows.length > 0) {
    return error(409, 'DUPLICATE_URL', 'このURLは既に登録されています');
  }

  // Insert with status='pending', is_active=false
  const result = await pool.query(
    `INSERT INTO event_sources (name, url, source_type, status, is_active)
     VALUES ($1, $2, $3, 'pending', false)
     RETURNING *`,
    [name.trim(), url, source_type]
  );

  return success(201, { source: result.rows[0] });
}

/**
 * Update an existing event source
 */
async function updateSource(pool, sourceId, body) {
  const { name, url, source_type } = body;

  // Validate name
  if (!isValidName(name)) {
    return error(400, 'VALIDATION_ERROR', '名前は必須で200文字以内で入力してください');
  }

  // Validate URL
  if (!url || !isValidUrl(url)) {
    return error(400, 'VALIDATION_ERROR', '有効なHTTPまたはHTTPS URLを入力してください');
  }

  // Validate source_type
  if (!isValidSourceType(source_type)) {
    return error(400, 'VALIDATION_ERROR', 'source_typeはhtml_link_listまたはhtml_scrapeを指定してください');
  }

  // Check URL uniqueness against OTHER records
  const dupCheck = await pool.query(
    'SELECT source_id FROM event_sources WHERE url = $1 AND source_id != $2',
    [url, sourceId]
  );
  if (dupCheck.rows.length > 0) {
    return error(409, 'DUPLICATE_URL', 'このURLは既に登録されています');
  }

  // Check if URL changed (fetch current record)
  const current = await pool.query(
    'SELECT url FROM event_sources WHERE source_id = $1',
    [sourceId]
  );
  if (current.rows.length === 0) {
    return error(404, 'NOT_FOUND', '指定されたイベントソースが見つかりません');
  }

  const urlChanged = current.rows[0].url !== url;

  // Build UPDATE query: if URL changed, reset status and is_active
  let result;
  if (urlChanged) {
    result = await pool.query(
      `UPDATE event_sources
       SET name = $1, url = $2, source_type = $3, status = 'pending', is_active = false
       WHERE source_id = $4
       RETURNING *`,
      [name.trim(), url, source_type, sourceId]
    );
  } else {
    result = await pool.query(
      `UPDATE event_sources
       SET name = $1, url = $2, source_type = $3
       WHERE source_id = $4
       RETURNING *`,
      [name.trim(), url, source_type, sourceId]
    );
  }

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', '指定されたイベントソースが見つかりません');
  }

  return success(200, { source: result.rows[0] });
}

/**
 * Delete an event source and nullify FK references in events table
 */
async function deleteSource(pool, sourceId) {
  // Remove FK references: set source_id = NULL on related events
  await pool.query(
    'UPDATE events SET source_id = NULL WHERE source_id = $1',
    [sourceId]
  );

  // Delete the event source record
  const result = await pool.query(
    'DELETE FROM event_sources WHERE source_id = $1 RETURNING source_id',
    [sourceId]
  );

  if (result.rows.length === 0) {
    return error(404, 'NOT_FOUND', '指定されたイベントソースが見つかりません');
  }

  return success(200, { message: 'Event source deleted successfully' });
}

/**
 * Toggle is_active for sources with status='active' only
 */
async function toggleActive(pool, sourceId) {
  // Only allow toggling if status='active'
  const current = await pool.query(
    'SELECT source_id, status FROM event_sources WHERE source_id = $1',
    [sourceId]
  );

  if (current.rows.length === 0) {
    return error(404, 'NOT_FOUND', '指定されたイベントソースが見つかりません');
  }

  if (current.rows[0].status !== 'active') {
    return error(400, 'INVALID_STATE', 'AI審査完了後に有効化できます');
  }

  // Toggle is_active boolean
  const result = await pool.query(
    `UPDATE event_sources
     SET is_active = NOT is_active
     WHERE source_id = $1 AND status = 'active'
     RETURNING *`,
    [sourceId]
  );

  return success(200, { source: result.rows[0] });
}

// ═══════════════════════════════════════════════════════════════
// Immediate AI Validation (Task 1.3)
// ═══════════════════════════════════════════════════════════════

/**
 * POST /admin/event-sources/{id}/validate
 * Immediately run AI validation on a pending source
 */
async function immediateValidation(pool, sourceId) {
  try {
    // Check source exists
    const current = await pool.query(
      'SELECT source_id, url, name, status FROM event_sources WHERE source_id = $1',
      [sourceId]
    );

    if (current.rows.length === 0) {
      return error(404, 'NOT_FOUND', '指定されたイベントソースが見つかりません');
    }

    // Must be pending
    if (current.rows[0].status !== 'pending') {
      return error(400, 'INVALID_STATE', 'AI判定はpending状態のソースにのみ実行できます');
    }

    const source = current.rows[0];

    // Fetch URL HTML (first 3000 chars)
    const html = await fetchUrlHtml(source.url);
    const htmlSnippet = html.substring(0, 3000);

    // Call Bedrock Claude for eligibility judgment
    const verdict = await judgeWithAI(source.url, htmlSnippet);

    if (verdict.decision === 'APPROVED') {
      await pool.query(
        `UPDATE event_sources
         SET status = 'active', is_active = true, reviewed_at = NOW(),
             rejection_reason = NULL
         WHERE source_id = $1`,
        [sourceId]
      );
    } else {
      await pool.query(
        `UPDATE event_sources
         SET status = 'rejected', is_active = false, reviewed_at = NOW(),
             rejection_reason = $1
         WHERE source_id = $2`,
        [verdict.reason, sourceId]
      );
    }

    return success(200, { decision: verdict.decision, reason: verdict.reason || null });
  } catch (err) {
    console.error('Immediate validation error:', err);
    return error(502, 'VALIDATION_FAILED', err.message);
  }
}

// ═══════════════════════════════════════════════════════════════
// Test Scrape (Task 1.4)
// ═══════════════════════════════════════════════════════════════

/**
 * POST /admin/event-sources/{id}/test-scrape
 * Run a test scrape on an active source (blacklist + whitelist only, no AI)
 */
async function testScrape(pool, sourceId) {
  try {
    // Check source exists
    const current = await pool.query(
      'SELECT source_id, url, name, source_type, status FROM event_sources WHERE source_id = $1',
      [sourceId]
    );

    if (current.rows.length === 0) {
      return error(404, 'NOT_FOUND', '指定されたイベントソースが見つかりません');
    }

    // Must be active
    if (current.rows[0].status !== 'active') {
      return error(400, 'INVALID_STATE', 'テストスクレイプはactive状態のソースにのみ実行できます');
    }

    const source = current.rows[0];

    // Fetch full HTML
    const html = await fetchUrlHtml(source.url);

    // Extract candidates
    const candidates = extractCandidatesLocal(html, source);
    const totalCandidates = candidates.length;

    // Apply blacklist + whitelist filters (skip AI for speed)
    const passed = [];
    for (const candidate of candidates) {
      // Layer 1: Blacklist
      if (isBlacklisted(candidate.title)) {
        continue;
      }

      // Layer 2: Whitelist scoring
      const score = getWhitelistScore(candidate.title);
      if (score >= WHITELIST_THRESHOLD) {
        passed.push(candidate);
      }
    }

    const passedFilters = passed.length;
    const sampleEvents = passed.slice(0, 5).map(c => c.title);

    return success(200, { totalCandidates, passedFilters, sampleEvents });
  } catch (err) {
    console.error('Test scrape error:', err);
    return error(502, 'SCRAPE_FAILED', err.message);
  }
}

// ═══════════════════════════════════════════════════════════════
// Override Source (Platform Admin - auth_level >= 8)
// ═══════════════════════════════════════════════════════════════

async function overrideSource(pool, sourceId, event) {
  const current = await pool.query(
    'SELECT source_id, status FROM event_sources WHERE source_id = $1', [sourceId]
  );
  if (current.rows.length === 0) return error(404, 'NOT_FOUND', '指定されたイベントソースが見つかりません');
  if (current.rows[0].status !== 'rejected') return error(400, 'INVALID_STATE', 'オーバーライドはrejected状態のソースにのみ実行できます');
  
  const result = await pool.query(
    `UPDATE event_sources SET status = 'active', is_active = true, reviewed_at = NOW(), rejection_reason = NULL WHERE source_id = $1 RETURNING *`,
    [sourceId]
  );
  return success(200, { source: result.rows[0] });
}

// ═══════════════════════════════════════════════════════════════
// Revalidate Source (Platform Admin)
// ═══════════════════════════════════════════════════════════════

async function revalidateSource(pool, sourceId) {
  const current = await pool.query(
    'SELECT source_id, url, status FROM event_sources WHERE source_id = $1', [sourceId]
  );
  if (current.rows.length === 0) return error(404, 'NOT_FOUND', '指定されたイベントソースが見つかりません');
  if (current.rows[0].status !== 'rejected') return error(400, 'INVALID_STATE', '再判定はrejected状態のソースにのみ実行できます');
  
  // Reset to pending first
  await pool.query("UPDATE event_sources SET status = 'pending', rejection_reason = NULL WHERE source_id = $1", [sourceId]);
  
  // Then run immediate validation (reuse existing function)
  return immediateValidation(pool, sourceId);
}

// ═══════════════════════════════════════════════════════════════
// Bulk Toggle (Platform Admin - auth_level >= 8)
// ═══════════════════════════════════════════════════════════════

async function bulkToggle(pool, body) {
  const { source_ids, is_active } = body;
  if (!Array.isArray(source_ids) || source_ids.length === 0) {
    return error(400, 'VALIDATION_ERROR', 'source_idsは空でない配列を指定してください');
  }

  let updated = 0;
  let skipped = 0;
  const skippedReasons = [];

  if (is_active) {
    const result = await pool.query(
      `UPDATE event_sources SET is_active = true WHERE source_id = ANY($1) AND status = 'active' RETURNING source_id`,
      [source_ids]
    );
    updated = result.rows.length;
    skipped = source_ids.length - updated;
    if (skipped > 0) skippedReasons.push(`${skipped}件はAI審査未完了のためスキップ`);
  } else {
    const result = await pool.query(
      `UPDATE event_sources SET is_active = false WHERE source_id = ANY($1) RETURNING source_id`,
      [source_ids]
    );
    updated = result.rows.length;
    skipped = source_ids.length - updated;
  }

  return success(200, { updated, skipped, skippedReasons });
}

// ═══════════════════════════════════════════════════════════════
// Helper: Fetch URL HTML
// ═══════════════════════════════════════════════════════════════

function fetchUrlHtml(url) {
  return new Promise((resolve, reject) => {
    const protocol = url.startsWith('https') ? https : http;
    const req = protocol.get(url, { timeout: 15000 }, (res) => {
      if (res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
        return fetchUrlHtml(res.headers.location).then(resolve).catch(reject);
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

// ═══════════════════════════════════════════════════════════════
// Helper: AI Judgment (copied from url-validator.js)
// ═══════════════════════════════════════════════════════════════

async function judgeWithAI(url, htmlSnippet) {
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

// ═══════════════════════════════════════════════════════════════
// Scraper utilities (copied from event-scraper.js)
// ═══════════════════════════════════════════════════════════════

// Layer 1: ブラックリスト（即除外パターン）
const BLACKLIST_PATTERNS = [
  // UI要素・ナビゲーション
  /^(トップ|ホーム|戻る|閉じる|開く|検索|ログイン|マイページ|サイトマップ)/,
  /メニュー|ナビゲーション|パンくず|フッター|ヘッダー/,
  /(language|english|中文|한국어|portuguese)/i,
  /^&nbsp;/,
  /[\t\n]{3,}/,
  /^\s*$/,
  /^(前|次|もっと見る|一覧へ|詳細|続きを読む|ページ)$/,
  /アクセシビリティ|文字サイズ|音声読み上げ|ページID/,
  /cookie|プライバシー|個人情報保護/i,

  // 行政用語（イベントではない）
  /パブリックコメント|入札|議会|条例|規則|計画策定|審議会/,
  /オープンデータ|届出|申請|届け出|届け|手続き/,
  /予算|決算|監査|選挙|人事|採用|職員募集/,
  /都市計画|道路工事|水道|ごみ|税|保険|年金/,
  /防災訓練|避難|警報|注意報/,
  /新型コロナ|ワクチン|感染症/,

  // 行政窓口サービス・定例事業（催事ではない）
  /行政相談|法律相談|無料相談|人権相談|消費生活相談/,
  /健診|健康診断|検診|歯科検診|がん検診|フッ化物/,
  /予防接種|乳幼児|母子|マタニティ|パパママ/,
  /離乳食|子育て(講座|相談|支援)|育児相談/,
  /人権啓発|啓発推進員|推進員養成/,
  /補助金|助成金|リフォーム補助|耐震(診断|改修)/,
  /アスベスト|老朽危険|ブロック塀/,
  /戸籍|届出|転入届|転出届|住民票/,

  // 福祉・保健の定例サービス
  /オレンジカフェ|認知症カフェ|サロン活動/,
  /制服循環|フードバンク|こども食堂|赤ちゃん食堂/,
  /自己発見プログラム|不登校|山村留学/,
  /業務量管理|健康確保措置|実施計画/,

  // カテゴリ名・抽象的分類名
  /^(お知らせ|新着情報|更新情報|重要なお知らせ|注意|ご案内)$/,
  /^(観光|文化|スポーツ|教育|福祉|医療|防災|環境|農業|商業|工業)$/,
  /^(アウトドア|インドア|グルメ|みやげ|お土産|特集|モデルコース)$/,
  /^(花・自然|芸術・美術|体験・ワークショップ|まつり・花火)$/,
  /^(スポット|体験|宿泊|交通|アクセス|マップ|地図)$/,

  // SNS・メディア関連
  /YouTube|Facebook|Instagram|Twitter|LINE|TikTok/i,
  /チャンネル登録|フォロー|シェア|いいね|リツイート/,
  /公式SNS|ソーシャルメディア/,

  // 文字数制限
  /^.{0,4}$/,   // 4文字以下
  /^.{100,}$/,  // 100文字以上
];

// Layer 2: ホワイトリスト（スコアリング）
const WHITELIST_INDICATORS = [
  { pattern: /20[2-3]\d/, weight: 2 },                       // 西暦年号
  { pattern: /令和[0-9０-９]+年/, weight: 2 },                // 和暦
  { pattern: /[0-9０-９]+月[0-9０-９]*日?/, weight: 1 },      // 月日表記
  { pattern: /第[0-9０-９]+回/, weight: 3 },                   // 「第〇回」
  { pattern: /(祭|まつり|フェス|フェア|マルシェ)/, weight: 3 },
  { pattern: /(花火|盆踊|夏祭|秋祭|冬祭|春祭)/, weight: 3 },
  { pattern: /(大会|コンクール|コンテスト|選手権)/, weight: 3 },
  { pattern: /(展示会|展覧会|美術展|企画展)/, weight: 3 },
  { pattern: /(コンサート|ライブ|演奏会|発表会|公演)/, weight: 3 },
  { pattern: /(ミュージカル|演劇|舞台|オペラ)/, weight: 3 },
  { pattern: /(フリーマーケット|フリマ|バザー|蚤の市)/, weight: 3 },
  { pattern: /(体験教室|ワークショップ)/, weight: 2 },
  { pattern: /(講座|セミナー)/, weight: 1 },
  { pattern: /(開催|開幕|開園|開場|受付開始)/, weight: 1 },
  { pattern: /(申込|募集|参加者|定員)/, weight: 1 },
  { pattern: /(夕涼み|納涼|キャンドル|イルミネーション)/, weight: 2 },
];

// ホワイトリスト合致に必要な最低スコア
const WHITELIST_THRESHOLD = 3;

/**
 * Layer 1: ブラックリスト判定
 */
function isBlacklisted(title) {
  return BLACKLIST_PATTERNS.some(pattern => pattern.test(title));
}

/**
 * Layer 2: ホワイトリストスコアリング
 */
function getWhitelistScore(title) {
  let score = 0;
  for (const indicator of WHITELIST_INDICATORS) {
    if (indicator.pattern.test(title)) {
      score += indicator.weight;
    }
  }
  return score;
}

/**
 * HTML候補抽出 (copied from event-scraper.js)
 */
function extractCandidatesLocal(html, source) {
  const candidates = [];

  if (source.source_type === 'html_link_list') {
    const linkRegex = /<a[^>]+href="([^"]+)"[^>]*>([\s\S]*?)<\/a>/gi;
    let match;
    while ((match = linkRegex.exec(html)) !== null) {
      const href = match[1];
      const text = cleanText(match[2]);
      if (text.length >= 5 && text.length <= 200 &&
          !href.includes('login') && !href.includes('admin') &&
          !href.includes('javascript:')) {
        candidates.push({
          title: text,
          source_url: href.startsWith('http') ? href : new URL(href, source.url).href,
        });
      }
    }
  } else if (source.source_type === 'html_scrape') {
    const blockRegex = /<(?:h[2-4]|li|dt|td)[^>]*>([\s\S]*?)<\/(?:h[2-4]|li|dt|td)>/gi;
    let match;
    while ((match = blockRegex.exec(html)) !== null) {
      const text = cleanText(match[1]);
      if (text.length >= 5 && text.length <= 200) {
        candidates.push({
          title: text,
          source_url: source.url,
        });
      }
    }
  }

  // 1ソースあたり最大30候補に制限
  return candidates.slice(0, 30);
}

/**
 * HTMLタグ除去 + テキストクリーニング
 */
function cleanText(html) {
  return html
    .replace(/<[^>]+>/g, '')
    .replace(/&nbsp;/g, ' ')
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/[\t\r\n]+/g, ' ')
    .replace(/\s{2,}/g, ' ')
    .trim();
}

// Export validation helpers for testing
module.exports = { isValidUrl, isValidName, isValidSourceType, isBlacklisted, getWhitelistScore, extractCandidatesLocal, cleanText };
module.exports.handler = wrapHandler(handler);
