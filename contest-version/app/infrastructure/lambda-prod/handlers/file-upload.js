'use strict';

const AWS = require('aws-sdk');
const { v4: uuidv4 } = require('uuid');
const { success, error, wrapHandler, getUserId, parseBody } = require('./shared/response');

const s3 = new AWS.S3({ region: 'ap-northeast-1' });
const ASSETS_BUCKET = process.env.ASSETS_BUCKET || 'ehime-navi-assets-dev';
const CDN_DOMAIN = process.env.CDN_DOMAIN || 'd3oqzbllfv6d2y.cloudfront.net';

// ファイルサイズ上限
const MAX_IMAGE_SIZE = 10 * 1024 * 1024;   // 10MB（画像）
const MAX_VIDEO_SIZE = 100 * 1024 * 1024;  // 100MB（動画）

// 許可フォーマット
const ALLOWED_IMAGE_FORMATS = ['jpeg', 'jpg', 'png', 'gif', 'webp'];
const ALLOWED_VIDEO_FORMATS = ['mp4', 'mov'];
const ALL_ALLOWED_FORMATS = [...ALLOWED_IMAGE_FORMATS, ...ALLOWED_VIDEO_FORMATS];

// Pre-signed URL有効期限
const PRESIGN_EXPIRY_IMAGE = 5 * 60;   // 5分（画像）
const PRESIGN_EXPIRY_VIDEO = 15 * 60;  // 15分（動画）

async function handler(event) {
  const method = event.httpMethod;
  const path = event.resource;
  const userId = getUserId(event);

  if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');

  // POST /upload/presign — Pre-signed URL発行（画像・動画対応）
  if (method === 'POST' && path === '/upload/presign') {
    const body = parseBody(event);
    return generatePresignedUrl(body, userId);
  }

  // POST /upload/transcode — トランスコーディングジョブ開始
  if (method === 'POST' && path === '/upload/transcode') {
    const body = parseBody(event);
    return startTranscodeJob(body, userId);
  }

  // GET /upload/status/{job_id} — ジョブステータス確認
  if (method === 'GET' && path === '/upload/status/{job_id}') {
    const jobId = (event.pathParameters || {}).job_id;
    return getTranscodeStatus(jobId);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

async function generatePresignedUrl(body, userId) {
  const { file_name, file_size, content_type, entity_type } = body;

  if (!file_name || !content_type || !entity_type) {
    return error(400, 'BAD_REQUEST', 'file_name, content_type, and entity_type are required');
  }

  // 拡張子チェック
  const ext = file_name.split('.').pop().toLowerCase();
  if (!ALL_ALLOWED_FORMATS.includes(ext)) {
    return error(400, 'INVALID_FORMAT', `Allowed formats: ${ALL_ALLOWED_FORMATS.join(', ')}`);
  }

  const isVideo = ALLOWED_VIDEO_FORMATS.includes(ext);
  const maxSize = isVideo ? MAX_VIDEO_SIZE : MAX_IMAGE_SIZE;

  // ファイルサイズチェック
  if (file_size && file_size > maxSize) {
    const maxMB = Math.round(maxSize / 1024 / 1024);
    return error(400, 'FILE_TOO_LARGE', `File size must be ${maxMB}MB or less`);
  }

  // S3キー生成: {entity_type}/{year}/{month}/{uuid}.{ext}
  const now = new Date();
  const year = now.getFullYear();
  const month = String(now.getMonth() + 1).padStart(2, '0');
  const fileId = uuidv4();
  const key = `${entity_type}/${year}/${month}/${fileId}.${ext}`;

  // Pre-signed URL生成
  const expiry = isVideo ? PRESIGN_EXPIRY_VIDEO : PRESIGN_EXPIRY_IMAGE;
  const params = {
    Bucket: ASSETS_BUCKET,
    Key: key,
    ContentType: content_type,
    Expires: expiry,
    Metadata: { 'uploaded-by': userId },
  };

  const uploadUrl = await s3.getSignedUrlPromise('putObject', params);
  const cdnUrl = `https://${CDN_DOMAIN}/${key}`;

  return success(200, {
    upload_url: uploadUrl,
    s3_key: key,
    cdn_url: cdnUrl,
    expires_in: expiry,
    is_video: isVideo,
  });
}

async function startTranscodeJob(body, userId) {
  const { s3_key, post_id } = body;

  if (!s3_key) {
    return error(400, 'BAD_REQUEST', 's3_key is required');
  }

  // NOTE: 実際のMediaConvert統合はAWS環境設定後に有効化
  // 現時点ではジョブIDを発行し、即座に completed を返す（MVP）
  // 将来: AWS.MediaConvert.createJob() で実際のトランスコードを実行

  const jobId = uuidv4();
  const inputKey = s3_key;
  const outputKey = s3_key.replace(/\.[^.]+$/, '_transcoded.mp4');
  const thumbnailKey = s3_key.replace(/\.[^.]+$/, '_thumb.jpg');

  const cdnVideoUrl = `https://${CDN_DOMAIN}/${outputKey}`;
  const cdnThumbnailUrl = `https://${CDN_DOMAIN}/${thumbnailKey}`;

  // MVP: トランスコードをスキップし、元動画をそのまま使用
  // 実際のMediaConvert統合後は status: 'processing' を返し、
  // MediaConvert完了通知でDBを更新する

  return success(200, {
    job_id: jobId,
    status: 'completed',
    video_url: `https://${CDN_DOMAIN}/${inputKey}`,
    thumbnail_url: cdnThumbnailUrl,
    message: 'MVP: using original video without transcoding',
  });
}

async function getTranscodeStatus(jobId) {
  if (!jobId) {
    return error(400, 'BAD_REQUEST', 'job_id is required');
  }

  // MVP: 常に completed を返す（MediaConvert統合後に実ステータスチェック）
  return success(200, {
    job_id: jobId,
    status: 'completed',
  });
}

exports.handler = wrapHandler(handler);
