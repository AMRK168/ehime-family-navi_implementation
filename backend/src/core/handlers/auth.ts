import type { Ctx } from '../context.js';
import { ok, type ApiResponse } from '../http.js';
import { asObject, reqString } from '../validation.js';

export async function guest(c: Ctx): Promise<ApiResponse> {
  const session = await c.deps.auth.issueGuest();
  const now = new Date().toISOString();
  await c.deps.tables.guests.put({ userId: session.userId, createdAt: now, lastSeenAt: now });
  return ok(session);
}

export async function refresh(c: Ctx): Promise<ApiResponse> {
  const refreshToken = reqString(asObject(c.body), 'refreshToken', 4096);
  const session = await c.deps.auth.refresh(refreshToken);
  const known = await c.deps.tables.guests.get(session.userId);
  const now = new Date().toISOString();
  await c.deps.tables.guests.put({ userId: session.userId, createdAt: known?.createdAt ?? now, lastSeenAt: now });
  return ok({ accessToken: session.accessToken, expiresIn: session.expiresIn });
}
