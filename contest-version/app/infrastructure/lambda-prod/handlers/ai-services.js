'use strict';

// ============================================================
// AI Services Handler - Phase 2: Amazon Bedrock統合予定
// ============================================================
// 現在はプレースホルダー実装（固定レスポンス）。
// Phase 2でAmazon Bedrock（おすすめ + モデレーション）に接続予定。
// このファイルのプレースホルダーデータはBedrock統合時に完全に置き換えること。
// ============================================================

const { success, error, wrapHandler, getUserId, parseBody } = require('./shared/response');

async function handler(event) {
  const method = event.httpMethod;
  const path = event.resource;
  const userId = getUserId(event);

  if (!userId) return error(401, 'UNAUTHORIZED', 'Authentication required');

  // POST /ai/recommend - Placeholder recommendations
  if (method === 'POST' && path === '/ai/recommend') {
    const body = parseBody(event);
    return getRecommendations(body, userId);
  }

  // POST /ai/moderate - Placeholder moderation
  if (method === 'POST' && path === '/ai/moderate') {
    const body = parseBody(event);
    return moderateContent(body);
  }

  return error(404, 'NOT_FOUND', 'Route not found');
}

async function getRecommendations(body, userId) {
  const { category, latitude, longitude, limit } = body;

  // Placeholder: Return mock recommendations
  // TODO: Integrate with Amazon Bedrock for AI-powered recommendations
  return success(200, {
    recommendations: [
      {
        type: 'event',
        id: 'placeholder-1',
        title: 'おすすめイベント',
        reason: 'お住まいの地域で人気のイベントです',
        score: 0.95,
      },
      {
        type: 'event',
        id: 'placeholder-2',
        title: 'お子様向けイベント',
        reason: 'お子様の年齢に合ったイベントです',
        score: 0.88,
      },
    ],
    model: 'placeholder',
    message: 'AI recommendations will be powered by Amazon Bedrock in a future update.',
  });
}

async function moderateContent(body) {
  const { content, content_type } = body;
  if (!content) return error(400, 'BAD_REQUEST', 'content is required');

  // Placeholder: Always pass moderation
  // TODO: Integrate with Amazon Bedrock for content moderation
  return success(200, {
    result: 'pass',
    confidence: 1.0,
    flags: [],
    model: 'placeholder',
    message: 'Content moderation will be powered by Amazon Bedrock in a future update.',
  });
}

exports.handler = wrapHandler(handler);
