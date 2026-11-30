import type { AuthedCtx } from '../context.js';
import { notFound, ok, type ApiResponse } from '../http.js';
import { normalizeListerCode } from '../ids.js';
import { asObject, reqString } from '../validation.js';

/** 存在しない、または失効したコードは 404。 */
export async function verify(c: AuthedCtx): Promise<ApiResponse> {
  const code = normalizeListerCode(reqString(asObject(c.body), 'code', 40));
  const found = await c.deps.tables.listerCodes.get(code);
  if (!found || found.revoked) throw notFound('コードが見つかりませんでした');
  return ok({ valid: true, ownerEventIds: found.ownerEventIds });
}
