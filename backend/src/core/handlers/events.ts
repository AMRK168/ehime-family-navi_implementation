import type { AuthedCtx } from '../context.js';
import { isPublished, toEventView } from '../eventView.js';
import { badRequest, notFound, ok, okPage, type ApiResponse } from '../http.js';
import { paginate } from '../pagination.js';
import { compareByNewest, compareByUpcoming, matchesFilter, parseFilter } from '../search.js';
import { todayJst } from '../dates.js';

/** GET /events (requirements.md 6章 2) */
export async function list(c: AuthedCtx): Promise<ApiResponse> {
  const filter = parseFilter(c.query);
  const sort = c.query.sort ?? 'startDate';
  if (sort !== 'startDate' && sort !== 'newest') throw badRequest('sort は startDate / newest のいずれかで指定してください');

  const today = todayJst();
  const matched = (await c.deps.tables.events.scan())
    .filter(isPublished)
    .filter((e) => matchesFilter(e, filter, today))
    // sort=startDate は「行ける日の近い順」(開催中のものは基準日扱い、同じ日は期間の短い順)。基準日は dateFrom、無ければ今日。
    .sort(sort === 'newest' ? compareByNewest : compareByUpcoming(filter.dateFrom ?? today));

  const page = paginate(matched, c.query);
  return okPage(page.items.map((e) => toEventView(e, c)), page.nextCursor, page.hasMore);
}

export async function detail(c: AuthedCtx): Promise<ApiResponse> {
  const event = await c.deps.tables.events.get(c.params.eventId as string);
  if (!event || !isPublished(event)) throw notFound('イベントが見つかりませんでした');
  return ok(toEventView(event, c));
}
