import type { AuthedCtx } from '../context.js';
import { badRequest, ok, type ApiResponse } from '../http.js';
import { IMAGE_EXTENSIONS, MAX_IMAGE_BYTES } from '../images.js';
import { newUuid } from '../ids.js';
import { asObject, reqInt } from '../validation.js';

/**
 * contentType は image/jpeg|png|webp のみ。
 * contentLength(任意)を渡すと 1〜5MB を検証し、署名条件に含める。
 * 省略時はサイズを署名で縛れない(S3の署名付きPUTは「ちょうどこの長さ」しか指定できないため)。
 */
export async function presign(c: AuthedCtx): Promise<ApiResponse> {
  const body = asObject(c.body);
  const ext = typeof body.contentType === 'string' ? IMAGE_EXTENSIONS[body.contentType] : undefined;
  if (!ext || typeof body.contentType !== 'string') {
    throw badRequest('contentType は image/jpeg / image/png / image/webp のいずれかで指定してください');
  }
  const contentLength = body.contentLength === undefined
    ? undefined
    : reqInt(body.contentLength, 'contentLength', 1, MAX_IMAGE_BYTES);

  const imageKey = `uploads/${newUuid()}.${ext}`;
  const { uploadUrl } = await c.deps.storage.presign({
    key: imageKey,
    contentType: body.contentType,
    contentLength,
    baseUrl: c.req.origin,
  });
  return ok({ uploadUrl, imageKey });
}
