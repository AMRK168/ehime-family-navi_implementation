import { AGE_BANDS, CATEGORIES, CHILD_AGE_BANDS, MUNICIPALITIES } from '../constants.js';
import type { AuthedCtx } from '../context.js';
import { badRequest, ok, type ApiResponse } from '../http.js';
import type { FamilyComposition, UserAttributes } from '../types.js';
import { asObject, rejectUnknownKeys, reqInt, reqOneOf, type JsonObject } from '../validation.js';

// 匿名属性。すべて任意・選択式で自由記述は受け付けない。
// 掲載申請(submissions)とは参照も結合もしない。このファイルは attributes テーブルだけを扱う。

const MAX_PEOPLE = 10;

function parseFamily(v: unknown): FamilyComposition {
  const o = asObject(v, 'familyComposition');
  rejectUnknownKeys(o, ['adults', 'children', 'childAgeBands']);
  const out: FamilyComposition = {};
  if (o.adults !== undefined) out.adults = reqInt(o.adults, 'adults', 0, MAX_PEOPLE);
  if (o.children !== undefined) out.children = reqInt(o.children, 'children', 0, MAX_PEOPLE);
  if (o.childAgeBands !== undefined) {
    if (!Array.isArray(o.childAgeBands) || o.childAgeBands.length > CHILD_AGE_BANDS.length) {
      throw badRequest('childAgeBands は配列で指定してください');
    }
    out.childAgeBands = [...new Set(o.childAgeBands.map((b) => reqOneOf(b, CHILD_AGE_BANDS, 'childAgeBands')))];
  }
  return out;
}

function parseInterests(v: unknown): string[] {
  if (!Array.isArray(v) || v.length > CATEGORIES.length) throw badRequest('interestCategories は配列で指定してください');
  return [...new Set(v.map((c) => reqOneOf(c, CATEGORIES, 'interestCategories')))];
}

export function parseAttributes(o: JsonObject, userId: string, now: string): UserAttributes {
  rejectUnknownKeys(o, ['familyComposition', 'ageBand', 'municipality', 'interestCategories']);
  const attrs: UserAttributes = { userId, updatedAt: now };
  if (o.familyComposition != null) attrs.familyComposition = parseFamily(o.familyComposition);
  if (o.ageBand != null) attrs.ageBand = reqOneOf(o.ageBand, AGE_BANDS, 'ageBand');
  if (o.municipality != null) attrs.municipality = reqOneOf(o.municipality, MUNICIPALITIES, 'municipality');
  if (o.interestCategories != null) attrs.interestCategories = parseInterests(o.interestCategories);
  return attrs;
}

/** 送られた内容で置き換える(送らなかった項目は消える)。 */
export async function put(c: AuthedCtx): Promise<ApiResponse> {
  const attrs = parseAttributes(asObject(c.body), c.userId, new Date().toISOString());
  await c.deps.tables.attributes.put(attrs);
  return ok({ saved: true });
}
