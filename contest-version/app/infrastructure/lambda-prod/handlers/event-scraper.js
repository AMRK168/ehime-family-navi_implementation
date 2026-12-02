'use strict';

/**
 * イベント自動取得スクレイパー（厳格判定版）
 * 
 * EventBridge Scheduler で1日2回（6:00, 18:00 JST）実行される。
 * event_sources テーブルの is_active=true のURLからイベント情報を取得し、
 * 3層フィルタリング（ブラックリスト → ホワイトリスト → Bedrock AI判定）を経て
 * events テーブルに新規イベントを追加する。
 * 
 * 判定方針: 行政システムのため「安全側に倒す」。迷ったら除外。
 */

const https = require('https');
const http = require('http');
const { getPool } = require('./shared/db');
const { success, error } = require('./shared/response');

const BEDROCK_REGION = process.env.REGION || 'ap-northeast-1';
const BEDROCK_MODEL_ID = 'anthropic.claude-3-haiku-20240307-v1:0';

// ═══════════════════════════════════════════════════════════════
// Layer 1: ブラックリスト（即除外パターン）
// ═══════════════════════════════════════════════════════════════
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

// ═══════════════════════════════════════════════════════════════
// Layer 2: ホワイトリスト（2つ以上合致必須）
// ═══════════════════════════════════════════════════════════════
const WHITELIST_INDICATORS = [
  { pattern: /20[2-3]\d/, weight: 2 },                       // 西暦年号
  { pattern: /令和[0-9０-９]+年/, weight: 2 },                // 和暦
  { pattern: /[0-9０-９]+月[0-9０-９]*日?/, weight: 1 },      // 月日表記（日付だけでは弱い）
  { pattern: /第[0-9０-９]+回/, weight: 3 },                   // 「第〇回」→ 定期催事の強い指標
  { pattern: /(祭|まつり|フェス|フェア|マルシェ)/, weight: 3 },
  { pattern: /(花火|盆踊|夏祭|秋祭|冬祭|春祭)/, weight: 3 },
  { pattern: /(大会|コンクール|コンテスト|選手権)/, weight: 3 },
  { pattern: /(展示会|展覧会|美術展|企画展)/, weight: 3 },
  { pattern: /(コンサート|ライブ|演奏会|発表会|公演)/, weight: 3 },
  { pattern: /(ミュージカル|演劇|舞台|オペラ)/, weight: 3 },
  { pattern: /(フリーマーケット|フリマ|バザー|蚤の市)/, weight: 3 },
  { pattern: /(体験教室|ワークショップ)/, weight: 2 },        // 単発催事の可能性
  { pattern: /(講座|セミナー)/, weight: 1 },                   // 行政研修の可能性もあるため弱め
  { pattern: /(開催|開幕|開園|開場|受付開始)/, weight: 1 },
  { pattern: /(申込|募集|参加者|定員)/, weight: 1 },
  { pattern: /(夕涼み|納涼|キャンドル|イルミネーション)/, weight: 2 },
];

// ホワイトリスト合致に必要な最低スコア
const WHITELIST_THRESHOLD = 3;
// Layer 3 に送るグレーゾーンの下限スコア
const GREYZONE_MIN = 2;

async function handler(event) {
  const pool = getPool();

  try {
    // アクティブなソース一覧を取得
    const sources = await pool.query(
      `SELECT source_id, url, name, source_type
       FROM event_sources WHERE is_active = true AND status = 'active'`
    );

    if (sources.rows.length === 0) {
      return success(200, { message: 'No active sources', imported: 0 });
    }

    let totalImported = 0;
    let totalFiltered = 0;
    const results = [];

    for (const source of sources.rows) {
      try {
        const html = await fetchUrl(source.url);
        const candidates = extractCandidates(html, source);

        let imported = 0;
        let filtered = 0;

        for (const candidate of candidates) {
          // Layer 1: ブラックリスト判定
          if (isBlacklisted(candidate.title)) {
            filtered++;
            continue;
          }

          // Layer 2: ホワイトリストスコアリング
          const score = getWhitelistScore(candidate.title);

          if (score >= WHITELIST_THRESHOLD) {
            // 高スコア: 直接登録
            const inserted = await insertEvent(pool, candidate, source.source_id);
            if (inserted) imported++;
          } else if (score >= GREYZONE_MIN) {
            // グレーゾーン: Layer 3 AI判定
            const isEvent = await judgeEventWithAI(candidate.title, source.url);
            if (isEvent) {
              const inserted = await insertEvent(pool, candidate, source.source_id);
              if (inserted) imported++;
            } else {
              filtered++;
            }
          } else {
            // 低スコア: 除外
            filtered++;
          }
        }

        // ソースのステータスを更新
        await pool.query(
          `UPDATE event_sources
           SET last_scraped_at = NOW(), last_status = 'success', error_message = NULL
           WHERE source_id = $1`,
          [source.source_id]
        );

        totalImported += imported;
        totalFiltered += filtered;
        results.push({
          source: source.name,
          candidates: candidates.length,
          imported,
          filtered,
          status: 'success',
        });
      } catch (srcErr) {
        await pool.query(
          `UPDATE event_sources
           SET last_scraped_at = NOW(), last_status = 'error', error_message = $1
           WHERE source_id = $2`,
          [srcErr.message, source.source_id]
        );
        results.push({ source: source.name, status: 'error', error: srcErr.message });
      }
    }

    return success(200, {
      message: `Scraping complete. ${totalImported} imported, ${totalFiltered} filtered.`,
      imported: totalImported,
      filtered: totalFiltered,
      sources: results,
    });
  } catch (err) {
    console.error('Scraper error:', err);
    return error(500, 'SCRAPER_ERROR', err.message);
  }
}

// ═══════════════════════════════════════════════════════════════
// HTML候補抽出
// ═══════════════════════════════════════════════════════════════
function extractCandidates(html, source) {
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
    // <h2>, <h3>, <h4>, <li>, <dt>, <td> 内のテキストを抽出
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

// ═══════════════════════════════════════════════════════════════
// Layer 1: ブラックリスト判定
// ═══════════════════════════════════════════════════════════════
function isBlacklisted(title) {
  return BLACKLIST_PATTERNS.some(pattern => pattern.test(title));
}

// ═══════════════════════════════════════════════════════════════
// Layer 2: ホワイトリストスコアリング
// ═══════════════════════════════════════════════════════════════
function getWhitelistScore(title) {
  let score = 0;
  for (const indicator of WHITELIST_INDICATORS) {
    if (indicator.pattern.test(title)) {
      score += indicator.weight;
    }
  }
  return score;
}

// ═══════════════════════════════════════════════════════════════
// Layer 3: Bedrock Claude AI判定
// ═══════════════════════════════════════════════════════════════
async function judgeEventWithAI(title, sourceUrl) {
  try {
    const prompt = `あなたは愛媛県の行政イベント情報システムの品質管理AIです。
以下のテキストが「一般市民が参加・来場できる実際のイベント」であるかを厳格に判定してください。

【イベントの定義（全て満たすこと）】
- 特定の日時に特定の場所で開催される「催事」である
- 一般市民が自由に参加または来場可能である
- 祭り、大会、展示会、コンサート、マルシェ、フリーマーケット、公演等の具体的催事である
- 通常の日常生活とは異なる「特別な催し」である

【イベントではないもの（1つでも該当すれば NOT_EVENT）】
- Webサイトのメニュー項目、カテゴリ名、ボタンラベル
- 観光スポットや常設施設の紹介名（道後温泉、しまなみ海道等）
- 行政手続き、制度説明、お知らせ、ニュース
- 抽象的な分類名（「アウトドア」「グルメ」「特集」等）
- SNSアカウントやメディアの名称

【特に除外すべきもの（行政サイト特有）】
- 健診・検診・予防接種（乳幼児健診、がん検診等）→ 定例保健事業
- 相談事業（行政相談、法律相談、育児相談、心の健康相談等）→ 窓口サービス
- 講座・教室で行政職員向け研修のもの（人権啓発推進員養成講座等）
- 補助金・助成金の募集案内（リフォーム補助、耐震診断等）
- 常設の福祉サービス（オレンジカフェ、こども食堂等）→ 定例事業
- 「お知らせ」「募集」のみの情報（〇〇の希望者募集等）
- 子育て支援の定例事業（離乳食講座、パパママスクール等）

【判定のコツ】
- 「第〇回」「〇〇祭」「〇〇大会」「〇〇フェア」「〇〇コンサート」→ 高確率でイベント
- 「〇〇講座」「〇〇教室」→ 一般市民向けの単発/期間限定のものならイベント、行政研修や定例ならNG
- 「〇〇展」→ 美術展・企画展ならイベント、常設展示ならNG
- 迷ったら NOT_EVENT（安全側に倒す）

【重要ルール】
- 確信度95%以上の場合のみ EVENT とすること
- 少しでも迷ったら必ず NOT_EVENT とすること
- 行政システムのため誤登録は絶対に許されない
- 「市民が楽しみに出かけていくような催し」だけを EVENT にする

【出力形式】JSON のみ:
{"result": "EVENT" or "NOT_EVENT"}

テキスト: "${title}"
ソースURL: ${sourceUrl}`;

    const response = await invokeBedrock(prompt);
    const jsonMatch = response.match(/\{[\s\S]*?\}/);
    if (jsonMatch) {
      const parsed = JSON.parse(jsonMatch[0]);
      return parsed.result === 'EVENT';
    }
  } catch (err) {
    console.error('AI judgment error:', err);
  }
  
  // エラー時・パース失敗時は安全側（除外）
  return false;
}

/**
 * AWS Bedrock Claude を呼び出す
 */
async function invokeBedrock(prompt) {
  const { BedrockRuntimeClient, InvokeModelCommand } = require('@aws-sdk/client-bedrock-runtime');
  
  const client = new BedrockRuntimeClient({ region: BEDROCK_REGION });
  
  const payload = {
    anthropic_version: 'bedrock-2023-05-31',
    max_tokens: 100,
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
// カテゴリ推測
// ═══════════════════════════════════════════════════════════════
function guessCategory(title) {
  if (/花火|祭|まつり|盆踊|夏|フェス/.test(title)) return 'アトラクション';
  if (/展|美術|アート|芸術|書道|陶芸/.test(title)) return '芸術';
  if (/体験|ワークショップ|教室|作り|講座/.test(title)) return '体験イベント';
  if (/山|海|川|公園|キャンプ|サイクリング|登山/.test(title)) return 'アウトドア';
  if (/コンサート|ライブ|演奏|音楽/.test(title)) return '音楽';
  if (/大会|マラソン|駅伝|競技/.test(title)) return 'スポーツ';
  if (/マルシェ|市|フリマ|バザー/.test(title)) return 'マルシェ';
  return '体験イベント';
}

// ═══════════════════════════════════════════════════════════════
// DB挿入（重複チェック付き）
// ═══════════════════════════════════════════════════════════════
async function insertEvent(pool, evt, sourceId) {
  // 重複チェック: 同じタイトル + 同じソース
  const existing = await pool.query(
    `SELECT event_id FROM events
     WHERE title = $1 AND source_id = $2`,
    [evt.title, sourceId]
  );

  if (existing.rows.length > 0) return false;

  // 手動登録イベントとの重複もチェック（類似タイトル）
  const similarCheck = await pool.query(
    `SELECT event_id FROM events
     WHERE title ILIKE '%' || $1 || '%' OR $1 ILIKE '%' || title || '%'
     LIMIT 1`,
    [evt.title]
  );

  if (similarCheck.rows.length > 0) return false;

  const defaultDate = new Date();
  defaultDate.setDate(defaultDate.getDate() + 7);

  await pool.query(
    `INSERT INTO events (title, description, category, source_id, source_url,
     auto_imported, date_time, latitude, longitude, address, last_synced_at)
     VALUES ($1, $2, $3, $4, $5, true, $6, 33.84, 132.77, '愛媛県', NOW())`,
    [
      evt.title,
      `${evt.title}（自動取得: ${new Date().toISOString().slice(0, 10)}）`,
      guessCategory(evt.title),
      sourceId,
      evt.source_url || null,
      defaultDate.toISOString(),
    ]
  );

  return true;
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
