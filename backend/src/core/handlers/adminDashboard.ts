import type { Ctx } from '../context.js';
import { addDays, isRealDate, todayJst } from '../dates.js';
import { badRequest, ok, type ApiResponse } from '../http.js';
import type { LogItem, UserAttributes } from '../types.js';

// 運営の管理画面のダッシュボードと利用者の一覧(operator_console_spec_v2.md 3.4)。
// 実証実験の問い(measurement_spec_v2.md の Q1〜Q5)を、その場で集計して返す。事業者のメンバーと isBusiness のログは外す。
// 規模が小さい間はテーブル全体を読んで集計する(件数が増えたら日次の集計表に切り替える)。

const VIAS = ['recommend', 'keyword', 'map', 'date', 'list', 'home_new'] as const;
const FUNNEL_TYPES = ['event_impression', 'event_tap', 'event_detail_view', 'reservation_created', 'visit_recorded'] as const;

/** ログの経由。決まった経由以外(未設定を含む)は other。 */
function viaOf(l: LogItem): string {
  const via = String(l.payload.via ?? '');
  return (VIAS as readonly string[]).includes(via) ? via : 'other';
}

function dayOf(iso: string): string {
  return todayJst(new Date(iso));
}

function countBy<T>(items: T[], key: (t: T) => string | undefined | null): Record<string, number> {
  const out: Record<string, number> = {};
  for (const it of items) {
    const k = key(it);
    if (k) out[k] = (out[k] ?? 0) + 1;
  }
  return out;
}

function hasChildren(a: UserAttributes): 'with' | 'without' | 'unknown' {
  const f = a.familyComposition;
  if (!f || (f.children === undefined && !f.childAgeBands?.length)) return 'unknown';
  return (f.children ?? 0) > 0 || (f.childAgeBands?.length ?? 0) > 0 ? 'with' : 'without';
}

function rate(n: number, d: number): number | null {
  return d === 0 ? null : Math.round((n / d) * 1000) / 10;
}

export async function dashboard(c: Ctx): Promise<ApiResponse> {
  const days = c.query.days === undefined || c.query.days === '' ? 30 : Number(c.query.days);
  if (!Number.isInteger(days) || days < 7 || days > 120) throw badRequest('days は7〜120の整数で指定してください');
  // 集計の開始日(実証実験の開始日)。これより前に作られた利用者(開発中の確認など)とその記録は数えない。記録は消さない。
  const start = c.query.start === undefined || c.query.start === '' ? null : c.query.start;
  if (start !== null && !isRealDate(start)) throw badRequest('start は YYYY-MM-DD で指定してください');
  const t = c.deps.tables;
  const [guests, attributes, reservations, visits, logs, businesses, submissions, events, runs] = await Promise.all([
    t.guests.scan(), t.attributes.scan(), t.reservations.scan(), t.visits.scan(), t.logs.scan(),
    t.businesses.scan(), t.submissions.scan(), t.events.scan(), t.collectionRuns.scan(),
  ]);
  const businessUsers = new Set(businesses.flatMap((b) => b.memberUserIds));
  const counted = new Set(guests.filter((g) => !businessUsers.has(g.userId) && (start === null || dayOf(g.createdAt) >= start)).map((g) => g.userId));
  const isUser = (userId: string) => counted.has(userId);
  const today = todayJst();
  const since = addDays(today, -(days - 1));
  const userLogs = logs.filter((l: LogItem) => !l.isBusiness && isUser(l.userId) && (start === null || dayOf(l.createdAt) >= start));
  const users = guests.filter((g) => isUser(g.userId));
  const attrs = attributes.filter((a) => isUser(a.userId));
  const rsv = reservations.filter((r) => isUser(r.userId));
  const vst = visits.filter((v) => isUser(v.userId));

  // ---- 利用者(Q1・Q4) ----
  const activeDays = new Map<string, Set<string>>(); // userId → ログのあった日
  for (const l of userLogs) {
    const set = activeDays.get(l.userId) ?? new Set<string>();
    set.add(dayOf(l.createdAt));
    activeDays.set(l.userId, set);
  }
  const activeWithin = (n: number) => [...activeDays.values()].filter((s) => [...s].some((d) => d >= addDays(today, -(n - 1)))).length;
  const daily = [];
  for (let d = since; d <= today; d = addDays(d, 1)) {
    daily.push({
      date: d,
      newUsers: users.filter((g) => dayOf(g.createdAt) === d).length,
      activeUsers: [...activeDays.values()].filter((s) => s.has(d)).length,
      reservations: rsv.filter((r) => dayOf(r.createdAt) === d).length,
      visits: vst.filter((v) => dayOf(v.visitedAt) === d).length,
    });
  }
  const reservers = new Set(rsv.map((r) => r.userId));
  const returning = (ids: string[]) => ids.filter((id) => (activeDays.get(id)?.size ?? 0) >= 2).length;
  const loggedUsers = [...activeDays.keys()];

  // ---- 経路別のファネル(Q2) ----
  const funnel = [...VIAS, 'other'].map((via) => {
    const counts: Record<string, number> = {};
    for (const type of FUNNEL_TYPES) counts[type] = userLogs.filter((l) => l.eventType === type && viaOf(l) === via).length;
    return {
      via,
      impressions: counts.event_impression ?? 0,
      taps: counts.event_tap ?? 0,
      detailViews: counts.event_detail_view ?? 0,
      reservations: counts.reservation_created ?? 0,
      visits: counts.visit_recorded ?? 0,
      impressionToReservation: rate(counts.reservation_created ?? 0, counts.event_impression ?? 0),
    };
  }).filter((f) => f.impressions + f.taps + f.detailViews + f.reservations + f.visits > 0);

  // ---- イベントごと ----
  const byEvent = new Map<string, { reservations: number; visits: number; detailViews: number }>();
  const bump = (id: string, k: 'reservations' | 'visits' | 'detailViews') => {
    const v = byEvent.get(id) ?? { reservations: 0, visits: 0, detailViews: 0 };
    v[k]++;
    byEvent.set(id, v);
  };
  for (const r of rsv) if (r.status === 'active') bump(r.eventId, 'reservations');
  for (const v of vst) bump(v.eventId, 'visits');
  for (const l of userLogs) if (l.eventType === 'event_detail_view' && typeof l.payload.eventId === 'string') bump(l.payload.eventId, 'detailViews');
  const eventById = new Map(events.map((e) => [e.eventId, e]));
  const topEvents = [...byEvent.entries()]
    .map(([eventId, v]) => ({ eventId, title: eventById.get(eventId)?.title ?? '(削除済み)', source: eventById.get(eventId)?.source ?? null, ...v }))
    .sort((a, b) => b.reservations - a.reservations || b.visits - a.visits || b.detailViews - a.detailViews)
    .slice(0, 10);
  const userEventIds = new Set(events.filter((e) => e.source === 'user_submitted').map((e) => e.eventId));

  const logCount = (type: string) => userLogs.filter((l) => l.eventType === type).length;
  const recentRuns = runs.sort((a, b) => b.startedAt.localeCompare(a.startedAt)).slice(0, 7);

  return ok({
    generatedAt: new Date().toISOString(),
    days,
    excludedBusinessMembers: businessUsers.size,
    start,
    excludedBeforeStart: start === null ? 0 : guests.filter((g) => !businessUsers.has(g.userId) && dayOf(g.createdAt) < start).length,
    users: {
      total: users.length,
      new7d: users.filter((g) => dayOf(g.createdAt) >= addDays(today, -6)).length,
      newInPeriod: users.filter((g) => dayOf(g.createdAt) >= since).length,
      dau: activeWithin(1),
      wau: activeWithin(7),
      mau: activeWithin(30),
      returningRate: rate(returning(loggedUsers), loggedUsers.length),
      returningRateReservers: rate(returning(loggedUsers.filter((id) => reservers.has(id))), loggedUsers.filter((id) => reservers.has(id)).length),
      returningRateOthers: rate(returning(loggedUsers.filter((id) => !reservers.has(id))), loggedUsers.filter((id) => !reservers.has(id)).length),
    },
    daily,
    attributes: {
      usersWithAttributes: attrs.length,
      rate: rate(attrs.length, users.length),
      ageBand: countBy(attrs, (a) => a.ageBand),
      municipality: countBy(attrs, (a) => a.municipality),
      children: countBy(attrs, hasChildren),
      childAgeBands: countBy(attrs.flatMap((a) => a.familyComposition?.childAgeBands ?? []), (b) => b),
      interests: countBy(attrs.flatMap((a) => a.interestCategories ?? []), (i) => i),
    },
    reservations: {
      total: rsv.length,
      active: rsv.filter((r) => r.status === 'active').length,
      cancelled: rsv.filter((r) => r.status === 'cancelled').length,
      users: reservers.size,
      onUserSubmittedEvents: rsv.filter((r) => r.status === 'active' && userEventIds.has(r.eventId)).length,
    },
    visits: {
      total: vst.length,
      users: new Set(vst.map((v) => v.userId)).size,
      byVia: countBy(vst, (v) => v.via ?? 'other'),
      // 予約に対する来訪の記録の割合(実際に行った人の推定)
      perReservation: rate(vst.length, rsv.filter((r) => r.status === 'active').length),
    },
    funnel,
    topEvents,
    submissions: {
      started: logCount('submission_started'),
      completed: logCount('submission_completed'),
      byStatus: countBy(submissions.filter((s) => start === null || dayOf(s.createdAt) >= start), (s) => s.status),
      businessesActive: businesses.filter((b) => b.status === 'active').length,
      businessesStopped: businesses.filter((b) => b.status !== 'active').length,
    },
    other: {
      scheduleOpened: logCount('schedule_opened'),
      lockedPageViews: countBy(userLogs.filter((l) => l.eventType === 'locked_page_view'), (l) => String(l.payload.page ?? 'other')),
      altAppLaunch: countBy(userLogs.filter((l) => l.eventType === 'alt_app_launch'), (l) => String(l.payload.target ?? 'other')),
      searches: countBy(userLogs.filter((l) => l.eventType === 'search_performed'), (l) => String(l.payload.method ?? 'other')),
      // 「☎ 確認する」・ホームページを押した回数(主催者に連絡しようとした数)
      organizerContact: countBy(userLogs.filter((l) => l.eventType === 'organizer_contact'), (l) => String(l.payload.method ?? 'other')),
    },
    collection: recentRuns.map((r) => ({ startedAt: r.startedAt, succeeded: r.sitesSucceeded, failed: r.sitesFailed, deferred: r.sitesDeferred ?? 0, added: r.eventsAdded, updated: r.eventsUpdated })),
  });
}

/**
 * 利用者(匿名のゲスト = ブラウザ)の一覧。新しい順。
 * 利用者ごとに、属性の要約・予定に入れている数・来訪の記録の数を返す(2026-12-16 の決定で戻した)。
 * 操作のログは返さない。氏名・連絡先はもともと持っていない。
 */
export async function guests(c: Ctx): Promise<ApiResponse> {
  const limit = c.query.limit === undefined || c.query.limit === '' ? 200 : Number(c.query.limit);
  if (!Number.isInteger(limit) || limit < 1 || limit > 1000) throw badRequest('limit は1〜1000の整数で指定してください');
  const t = c.deps.tables;
  const [all, attributes, reservations, visits, businesses] = await Promise.all([
    t.guests.scan(), t.attributes.scan(), t.reservations.scan(), t.visits.scan(), t.businesses.scan(),
  ]);
  const attrBy = new Map(attributes.map((a) => [a.userId, a]));
  const memberOf = new Map<string, string>();
  for (const b of businesses) for (const u of b.memberUserIds) memberOf.set(u, b.businessId);
  const activeRsv = countBy(reservations.filter((r) => r.status === 'active'), (r) => r.userId);
  const visitCount = countBy(visits, (v) => v.userId);
  const sorted = all.sort((a, b) => b.createdAt.localeCompare(a.createdAt));
  return ok({
    total: sorted.length,
    items: sorted.slice(0, limit).map((g) => {
      const a = attrBy.get(g.userId);
      return {
        userId: g.userId,
        createdAt: g.createdAt,
        lastSeenAt: g.lastSeenAt,
        businessId: memberOf.get(g.userId) ?? null,
        attributes: a ? {
          ageBand: a.ageBand ?? null,
          municipality: a.municipality ?? null,
          children: hasChildren(a),
          childAgeBands: a.familyComposition?.childAgeBands ?? [],
          interests: a.interestCategories ?? [],
        } : null,
        reservations: activeRsv[g.userId] ?? 0,
        visits: visitCount[g.userId] ?? 0,
      };
    }),
  });
}
