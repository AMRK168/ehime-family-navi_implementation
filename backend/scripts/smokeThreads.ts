// smoke.ts から呼ぶ: 運営とのやりとり(operator_console_spec_v2.md)。とくに他人のスレッドを見られないことを確かめる。
type Json = Record<string, any>;
interface Res {
  status: number;
  json: Json;
}
type Call = (method: string, path: string, opts?: { token?: string; body?: unknown; headers?: Record<string, string> }) => Promise<Res>;

export interface ThreadSmokeCtx {
  call: Call;
  check: (name: string, cond: boolean, detail?: unknown) => void;
  section: (name: string) => void;
  guest: () => Promise<{ userId: string; token: string }>;
  adm: Record<string, string>;
  run: string;
  u1: { userId: string; token: string };
  u2: { userId: string; token: string };
  /** u1 の申請(承認済み・事業者 A)。スレッド ID = 申請 ID */
  threadA1: string;
  businessA: string;
  draft: Json;
  subBase: Json;
}

export async function runThreadChecks(x: ThreadSmokeCtx): Promise<void> {
  const { call, check, section, adm, run, u1, u2, threadA1, businessA } = x;
  const errCode = (r: Res) => r.json.error?.code as string | undefined;
  const msgs = async (token: string, id = threadA1) => (await call('GET', `/threads/${id}/messages`, { token })).json.data as Json[];

  section('運営とのやりとり(利用者側)');
  const mine = (await call('GET', '/me/threads', { token: u1.token })).json.data as Json[];
  const t1 = mine.find((t) => t.threadId === threadA1);
  check('GET /me/threads: 自分の申請のスレッド(掲載中・運営の最終日時つき、本文なし)', t1?.submissionStatus === 'published' && !!t1.lastOperatorMessageAt && !('body' in t1), mine);
  const m1 = await msgs(u1.token);
  check('受付・承認の知らせが自動で入っている', m1.some((m) => m.from === 'system' && m.body.startsWith('申請を受け付けました')) &&
    m1.some((m) => m.from === 'system' && m.body.startsWith('承認しました')), m1.map((m) => m.body));
  check('変更の申請・反映もスレッドに並ぶ', m1.some((m) => m.kind === 'request' && m.mine === true) && m1.some((m) => m.body.startsWith('変更を反映しました')), m1.map((m) => `${m.kind}:${m.body.slice(0, 12)}`));
  check('古い順に並ぶ', m1.every((m, i) => i === 0 || m1[i - 1]!.messageId <= m.messageId));
  check('メッセージにゲスト ID は出ない', !JSON.stringify(m1).includes(u1.userId));

  const sent = await call('POST', `/threads/${threadA1}/messages`, { token: u1.token, body: { body: `${run} 駐車場はありますか` } });
  check('申請者がメッセージを送れる(201・mine=true)', sent.status === 201 && sent.json.data.from === 'applicant' && sent.json.data.mine === true, sent.json);
  check('空・1001字は 400', (await call('POST', `/threads/${threadA1}/messages`, { token: u1.token, body: { body: ' ' } })).status === 400 &&
    (await call('POST', `/threads/${threadA1}/messages`, { token: u1.token, body: { body: 'あ'.repeat(1001) } })).status === 400);

  section('他人のスレッドは見られない');
  const stranger = [
    await call('GET', `/threads/${threadA1}/messages`, { token: u2.token }),
    await call('POST', `/threads/${threadA1}/messages`, { token: u2.token, body: { body: '覗き見' } }),
    await call('GET', '/threads/sub_nope/messages', { token: u1.token }),
  ];
  check('関係のないゲスト・存在しないスレッドはどれも同じ 404', stranger.every((r) => r.status === 404 && errCode(r) === 'NOT_FOUND'), stranger.map((r) => r.status));
  check('関係のないゲストの一覧に出ない', !((await call('GET', '/me/threads', { token: u2.token })).json.data as Json[]).some((t) => t.threadId === threadA1));
  check('運営への書き込みが漏れていない', !(await msgs(u1.token)).some((m) => m.body === '覗き見'));

  section('事業者の別の端末');
  const link = (await call('POST', `/admin/businesses/${businessA}/link-codes`, { headers: adm })).json.data;
  const u5 = await x.guest();
  await call('POST', '/business-links/redeem', { token: u5.token, body: { code: link.code } });
  const m5 = await msgs(u5.token);
  check('同じ事業者の別の端末は見られる(自分の送信ではないので mine=false)', m5.some((m) => m.body === `${run} 駐車場はありますか` && m.mine === false), m5.length);
  await call('DELETE', `/admin/businesses/${businessA}/members/${u5.userId}`, { headers: adm });
  check('メンバーを外すと見られなくなる', (await call('GET', `/threads/${threadA1}/messages`, { token: u5.token })).status === 404);

  section('運営側');
  check('X-Admin-Key 無しは 403', (await call('GET', '/admin/threads')).status === 403);
  const list1 = (await call('GET', '/admin/threads', { headers: adm })).json.data as Json[];
  check('GET /admin/threads: 申請者のメッセージで未読になる', list1.find((t) => t.threadId === threadA1)?.unread === true, list1.find((t) => t.threadId === threadA1));
  const opened = await call('GET', `/admin/threads/${threadA1}/messages`, { headers: adm });
  check('運営が開くと既読になる', opened.status === 200 && ((await call('GET', '/admin/threads', { headers: adm })).json.data as Json[]).find((t) => t.threadId === threadA1)?.unread === false);
  const before = ((await call('GET', '/me/threads', { token: u1.token })).json.data as Json[]).find((t) => t.threadId === threadA1)?.lastOperatorMessageAt;
  const reply = await call('POST', `/admin/threads/${threadA1}/messages`, { headers: adm, body: { body: '店舗前に3台分あります' } });
  const after = ((await call('GET', '/me/threads', { token: u1.token })).json.data as Json[]).find((t) => t.threadId === threadA1)?.lastOperatorMessageAt;
  check('運営の返信が届き、lastOperatorMessageAt が新しくなる(未読の印の元)', reply.status === 201 && after > before &&
    (await msgs(u1.token)).some((m) => m.from === 'operator' && m.body === '店舗前に3台分あります'), { before, after });

  section('申請の見送り');
  const u6 = await x.guest();
  const s6 = await call('POST', '/submissions', { token: u6.token, body: { ...x.subBase, eventDraft: { ...x.draft, title: `${run} 見送り`, imageKey: undefined } } });
  const sid = s6.json.data.submissionId as string;
  check('承認前の申請者も自分のスレッドを見られる(確認中)', ((await call('GET', '/me/threads', { token: u6.token })).json.data as Json[]).some((t) => t.threadId === sid && t.submissionStatus === 'received'));
  check('理由なしの見送りは 400', (await call('POST', `/admin/submissions/${sid}/reject`, { headers: adm, body: {} })).status === 400);
  const rj = await call('POST', `/admin/submissions/${sid}/reject`, { headers: adm, body: { reason: '開催日が確認できませんでした' } });
  const m6 = await msgs(u6.token, sid);
  check('見送ると rejected になり、理由がスレッドに届く', rj.json.data?.status === 'rejected' && m6.some((m) => m.body === '今回は掲載を見送りました。理由: 開催日が確認できませんでした') &&
    ((await call('GET', '/me/threads', { token: u6.token })).json.data as Json[]).some((t) => t.threadId === sid && t.submissionStatus === 'rejected'), m6.map((m) => m.body));
  check('見送った申請の承認・再度の見送りは 409', (await call('POST', `/admin/submissions/${sid}/approve`, { headers: adm, body: {} })).status === 409 &&
    (await call('POST', `/admin/submissions/${sid}/reject`, { headers: adm, body: { reason: 'x' } })).status === 409);
  check('見送り後も申請者は返信できる', (await call('POST', `/threads/${sid}/messages`, { token: u6.token, body: { body: '日付を確認しました' } })).status === 201);

  section('送信の上限');
  const statuses: number[] = [];
  for (let i = 0; i < 29; i++) statuses.push((await call('POST', `/threads/${sid}/messages`, { token: u6.token, body: { body: `連投${i}` } })).status);
  const over = await call('POST', `/threads/${sid}/messages`, { token: u6.token, body: { body: '31件目' } });
  check('1日30件まで(31件目は 429)', statuses.every((s) => s === 201) && over.status === 429 && errCode(over) === 'RATE_LIMITED', { statuses: [...new Set(statuses)], over: over.status });
  check('上限でも運営の返信はできる', (await call('POST', `/admin/threads/${sid}/messages`, { headers: adm, body: { body: '確認します' } })).status === 201);

  section('事業者の停止と再開');
  const visibleA = async () => ((await call('GET', `/events?keyword=${encodeURIComponent(run)}&limit=50`, { token: u2.token })).json.data as Json[]).length;
  const beforeStop = await visibleA();
  const stop = await call('POST', `/admin/businesses/${businessA}/suspend`, { headers: adm });
  check('停止すると掲載がすべて非公開になる', stop.status === 200 && stop.json.data.listingsHidden > 0 && beforeStop > 0 &&
    !((await call('GET', `/events?keyword=${encodeURIComponent(run)}&limit=50`, { token: u2.token })).json.data as Json[]).some((e) => e.title.includes('改名')), stop.json);
  check('停止中は、申請の履歴で「停止中」(suspended)になる', ((await call('GET', '/me/threads', { token: u1.token })).json.data as Json[]).some((t) => t.threadId === threadA1 && t.submissionStatus === 'suspended'));
  check('停止中は掲載管理が使えない(403)・事業者ではない', (await call('GET', '/my-listings', { token: u1.token })).status === 403 &&
    (await call('GET', '/me/business', { token: u1.token })).json.data.isBusiness === false);
  const afterStop = await msgs(u1.token);
  check('停止中も申請者はやりとりを見られ、停止の知らせが届く', afterStop.some((m) => m.body.startsWith('運営が事業者の登録を停止しました')) &&
    (await call('POST', `/threads/${threadA1}/messages`, { token: u1.token, body: { body: '停止の理由を教えてください' } })).status === 201);
  check('停止中にもう一度停止しても知らせは増えない', (await call('POST', `/admin/businesses/${businessA}/suspend`, { headers: adm })).status === 200 &&
    (await msgs(u1.token)).filter((m) => m.body.startsWith('運営が事業者の登録を停止しました')).length === 1);
  const re = await call('POST', `/admin/businesses/${businessA}/reactivate`, { headers: adm });
  check('再開すると掲載と掲載管理が戻る', re.status === 200 && re.json.data.status === 'active' && (await call('GET', '/my-listings', { token: u1.token })).status === 200 &&
    (await visibleA()) === beforeStop, re.json);
  check('停止していない事業者の再開は 409', (await call('POST', `/admin/businesses/${businessA}/reactivate`, { headers: adm })).status === 409);

  section('ダッシュボード・利用者の一覧(運営)');
  const dash = await call('GET', '/admin/dashboard?days=14', { headers: adm });
  const dd = dash.json.data;
  check('GET /admin/dashboard: 利用者・属性・予約・来訪・経路別・日別を返す', dash.status === 200 && dd.users.total > 0 && dd.daily.length === 14 &&
    typeof dd.attributes.usersWithAttributes === 'number' && typeof dd.reservations.active === 'number' && typeof dd.visits.total === 'number' && Array.isArray(dd.funnel), dd && Object.keys(dd));
  check('ダッシュボードは事業者のメンバーを数えない', dd.excludedBusinessMembers >= 1);
  check('days の不正値は 400 / キー無しは 403', (await call('GET', '/admin/dashboard?days=3', { headers: adm })).status === 400 && (await call('GET', '/admin/dashboard')).status === 403);
  const gl = await call('GET', '/admin/guests?limit=5', { headers: adm });
  const glItems: Json[] = gl.json.data?.items ?? [];
  check('GET /admin/guests: 新しい順・属性の要約・予定と来訪の件数', gl.status === 200 && glItems.length <= 5 && gl.json.data.total >= glItems.length &&
    glItems.every((g: Json) => typeof g.reservations === 'number' && typeof g.visits === 'number' && 'attributes' in g) &&
    glItems.every((g: Json, i: number) => i === 0 || String(glItems[i - 1].createdAt) >= String(g.createdAt)), glItems[0]);
  const glAll = await call('GET', '/admin/guests?limit=1000', { headers: adm });
  check('GET /admin/guests: 予定に入れた人は予定の数が出る', glAll.status === 200 && glAll.json.data.items.some((g: Json) => g.reservations > 0),
    glAll.json.data?.items?.slice(0, 3));
  const future = await call('GET', '/admin/dashboard?days=14&start=2099-01-01', { headers: adm });
  check('集計の開始日より前の利用者は数えない(記録は残る)', future.status === 200 && future.json.data.users.total === 0 && future.json.data.excludedBeforeStart > 0 &&
    (await call('GET', '/admin/guests?limit=5', { headers: adm })).json.data.total > 0 && (await call('GET', '/admin/dashboard?start=2026-13-01', { headers: adm })).status === 400);

  section('主催者への連絡の記録');
  const contactLog = await call('POST', '/logs', { token: u2.token, body: { events: [{ eventType: 'organizer_contact', payload: { eventId: 'evt_sample01', method: 'phone', via: 'recommend' } }, { eventType: 'organizer_contact', payload: { eventId: 'evt_sample01', method: 'website' } }] } });
  const dash2 = (await call('GET', '/admin/dashboard?days=14', { headers: adm })).json.data;
  check('organizer_contact(☎ 確認する・ホームページ)を受け付け、ダッシュボードで数える', contactLog.status === 202 && dash2.other.organizerContact.phone >= 1 && dash2.other.organizerContact.website >= 1, dash2?.other);

  section('収集の記録(運営)');
  const runs = await call('GET', '/admin/collection-runs?limit=5', { headers: adm });
  check('GET /admin/collection-runs 200 / limit 不正は 400', runs.status === 200 && Array.isArray(runs.json.data) &&
    (await call('GET', '/admin/collection-runs?limit=0', { headers: adm })).status === 400);
}
