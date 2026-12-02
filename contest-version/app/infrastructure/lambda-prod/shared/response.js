'use strict';

const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'Content-Type,Authorization,X-Amz-Date,X-Api-Key',
  'Access-Control-Allow-Methods': 'GET,POST,PUT,DELETE,OPTIONS',
  'Content-Type': 'application/json',
};

function success(statusCode, body) {
  return {
    statusCode,
    headers: CORS_HEADERS,
    body: JSON.stringify(body),
  };
}

function error(statusCode, code, message) {
  return {
    statusCode,
    headers: CORS_HEADERS,
    body: JSON.stringify({ error: { code, message } }),
  };
}

function wrapHandler(handler) {
  return async (event) => {
    // Handle CORS preflight
    if (event.httpMethod === 'OPTIONS') {
      return success(200, {});
    }
    try {
      return await handler(event);
    } catch (err) {
      console.error('Unhandled error:', err);
      return error(500, 'INTERNAL_ERROR', 'Internal server error');
    }
  };
}

function getUserId(event) {
  try {
    return event.requestContext.authorizer.claims.sub;
  } catch (e) {
    return null;
  }
}

function getUserEmail(event) {
  try {
    return event.requestContext.authorizer.claims.email || null;
  } catch (e) {
    return null;
  }
}

function getUserAuthLevel(event) {
  try {
    const level = event.requestContext.authorizer.claims['custom:auth_level'];
    return level ? parseInt(level, 10) : 0;
  } catch (e) {
    return 0;
  }
}

function getUserTenantId(event) {
  try {
    return event.requestContext.authorizer.claims['custom:tenant_id'] || 'tenant_ehime';
  } catch (e) {
    return 'tenant_ehime';
  }
}

function requireAuthLevel(event, minLevel) {
  const level = getUserAuthLevel(event);
  if (level < minLevel) {
    return error(403, 'FORBIDDEN', `Insufficient permissions. Required level: ${minLevel}`);
  }
  return null;
}

function parseBody(event) {
  try {
    return JSON.parse(event.body || '{}');
  } catch (e) {
    return {};
  }
}

module.exports = { success, error, wrapHandler, getUserId, getUserEmail, getUserAuthLevel, getUserTenantId, requireAuthLevel, parseBody, CORS_HEADERS };
