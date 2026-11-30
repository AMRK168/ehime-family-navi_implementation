import { SUBMISSION_STATUSES } from '../constants.js';
import type { Ctx } from '../context.js';
import { jstDateOf } from '../dates.js';
import { coordsFields, inEhime, parseOptionalCoordinates } from '../geo.js';
import { conflict, notFound, ok, type ApiResponse } from '../http.js';
import { buildImageUrl } from '../images.js';
import { generateListerCode, newId } from '../ids.js';
import { MUNICIPALITY_NAMES } from '../constants.js';
import { municipalityFromText } from '../personalization.js';
import type { LatLng } from '../../ports/geocoder.js';
import type { EventRecord, Submission } from '../types.js';
import { isObject, reqOneOf } from '../validation.js';

const MAX_CODE_ATTEMPTS = 5;

/** 申請一覧。連絡先を含む(運営確認用)ので /admin 配下だけで返す。 */
export async function listSubmissions(c: Ctx): Promise<ApiResponse> {
  const status = c.query.status ? reqOneOf(c.query.status, SUBMISSION_STATUSES, 'status') : undefined;
  const all = await c.deps.tables.submissions.scan();
  return ok(all.filter((s) => !status || s.status === status).sort((a, b) => b.createdAt.localeCompare(a.createdAt)));
}

function buildEvent(s: Submission, c: Ctx, eventId: string, code: string, now: string, coords: LatLng | null): EventRecord {
  const d = s.eventDraft;
  const event: EventRecord = {
    eventId,
    title: d.title,
    description: d.description,
    locationName: d.locationName,
    latitude: coords?.lat ?? null,
    longitude: coords?.lng ?? null,
    startDate: d.startDate,
    endDate: d.endDate,
    category: 'other',
    imageKey: d.imageKey,
    imageUrl: d.imageKey ? buildImageUrl(c.deps.config.assetBaseUrl, d.imageKey, c.req.origin) : null,
    source: 'user_submitted',
    sourceSiteId: null,
    sourceUrl: null,
    displayDeadline: jstDateOf(d.endDate),
    completeness: 'full',
    missingFields: [],
    submissionStatus: 'published',
    listerCode: code,
    createdAt: now,
  };
  const municipality = municipalityFromText(d.locationName);
  if (municipality) event.municipality = municipality;
  // 座標の出どころ・取得日時。自動取得に失敗した場合も、再試行されないよう試みた日時を残す。
  Object.assign(event, coordsFields(coords, now, coords?.source === 'manual' ? undefined : now));
  // 電話番号は掲載許可があるときだけ公開データに入れる。
  if (s.phonePublishAllowed) event.contactPhone = s.applicantContact;
  return event;
}

async function issueCode(c: Ctx): Promise<string> {
  for (let i = 0; i < MAX_CODE_ATTEMPTS; i++) {
    const code = generateListerCode();
    if (!(await c.deps.tables.listerCodes.get(code))) return code;
  }
  throw new Error('掲載者コードの採番に失敗しました');
}

/** geocoder で locationName から座標を引く。失敗・範囲外・例外はすべて null(承認は止めない)。 */
async function geocodeOrNull(c: Ctx, submissionId: string, locationName: string): Promise<LatLng | null> {
  try {
    const slug = municipalityFromText(locationName);
    const found = await c.deps.geocoder(locationName, slug ? { municipality: MUNICIPALITY_NAMES[slug] } : undefined);
    if (found && Number.isFinite(found.lat) && Number.isFinite(found.lng) && inEhime(found.lat, found.lng)) return found;
    return null;
  } catch (err) {
    console.warn(`[approve] ${submissionId}: ジオコーディングに失敗したため座標なしで承認します:`, err instanceof Error ? err.message : String(err));
    return null;
  }
}

/**
 * 承認: イベント公開 + 掲載者コード発行。二重承認は 409。
 * 座標は、ボディの latitude/longitude(愛媛県内・両方必須)があればそれを、無ければ locationName から自動取得(失敗時 null)。
 */
export async function approve(c: Ctx): Promise<ApiResponse> {
  const submissionId = c.params.id as string;
  const manual = parseOptionalCoordinates(isObject(c.body) ? c.body : {});
  const submission = await c.deps.tables.submissions.get(submissionId);
  if (!submission) throw notFound('申請が見つかりませんでした');
  if (submission.status !== 'received') throw conflict('この申請はすでに処理済みです');

  // 運営が指定した座標は manual(期限なし)。自動取得したものは出どころを引き継ぐ(google は28日で更新/削除)。
  const coords: LatLng | null = manual ? { ...manual, source: 'manual' } : await geocodeOrNull(c, submissionId, submission.eventDraft.locationName);
  const now = new Date().toISOString();
  const eventId = newId('evt');
  const code = await issueCode(c);

  await c.deps.tables.events.put(buildEvent(submission, c, eventId, code, now, coords));
  await c.deps.tables.listerCodes.put({ code, ownerEventIds: [eventId], issuedAt: now, revoked: false });
  await c.deps.tables.submissions.put({ ...submission, status: 'published', eventId, listerCode: code, approvedAt: now });
  return ok({ submissionId, status: 'published', eventId, listerCode: code, latitude: coords?.lat ?? null, longitude: coords?.lng ?? null });
}
