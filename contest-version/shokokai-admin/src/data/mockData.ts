import { Business, BusinessApplication, FlaggedPost, KpiData } from '../types';

/** モック事業者データ */
export const mockBusinesses: Business[] = [
  {
    id: 'biz_001', name: '道後カフェ まどんな', tier: 'tier1',
    area: '松山市', address: '松山市道後湯之町5-1',
    status: 'active', registeredAt: '2026-04-01',
    instagramLinked: true, lastSyncAt: '2026-06-25T10:30:00',
    childFriendlyFeatures: ['キッズスペース', 'ベビーカー入店可'],
  },
  {
    id: 'biz_002', name: 'みかん農園 はまだ', tier: 'tier1',
    area: '八幡浜市', address: '八幡浜市向灘2-3',
    status: 'active', registeredAt: '2026-04-15',
    instagramLinked: false, lastSyncAt: null,
    childFriendlyFeatures: ['駐車場あり', 'トイレ完備'],
  },
  {
    id: 'biz_003', name: '伊予鉄グループ', tier: 'tier3',
    area: '松山市', address: '松山市湊町4-4-1',
    status: 'active', registeredAt: '2026-03-01',
    instagramLinked: true, lastSyncAt: '2026-06-24T18:00:00',
    childFriendlyFeatures: ['バリアフリー'],
  },
  {
    id: 'biz_004', name: '今治タオル工房 織姫', tier: 'tier2',
    area: '今治市', address: '今治市蒼社町1-2-3',
    status: 'suspended', registeredAt: '2026-05-01',
    instagramLinked: false, lastSyncAt: null,
    childFriendlyFeatures: ['体験コーナー'],
  },
  {
    id: 'biz_005', name: '愛媛大学附属中学校', tier: 'tier4',
    area: '松山市', address: '松山市文京町3',
    status: 'active', registeredAt: '2026-06-01',
    instagramLinked: false, lastSyncAt: null,
    childFriendlyFeatures: [],
  },
];

/** モック申請データ */
export const mockApplications: BusinessApplication[] = [
  {
    id: 'app_001', applicantName: '宇和島じゃこ天本舗',
    businessType: '飲食・物販', requestedTier: 'tier1',
    description: '宇和島名物じゃこ天の製造販売。店内飲食スペースあり。',
    appliedAt: '2026-06-20', status: 'pending',
  },
  {
    id: 'app_002', applicantName: '新居浜ものづくり工房',
    businessType: '体験・ワークショップ', requestedTier: 'tier2',
    description: '子ども向け工作教室を毎週開催。法人格あり。従業員12名。',
    appliedAt: '2026-06-22', status: 'pending',
  },
];

/** モック投稿モデレーションデータ */
export const mockFlaggedPosts: FlaggedPost[] = [
  {
    id: 'post_001', postContent: '最高の体験でした！子どもも大喜び',
    spotName: '道後カフェ まどんな', flagReason: '誤検知（問題なし）',
    flaggedAt: '2026-06-25T14:00:00', aiConfidence: 0.35, status: 'pending',
  },
  {
    id: 'post_002', postContent: '※投稿内容非表示（AI判定：不適切表現の疑い）',
    spotName: 'みかん農園 はまだ', flagReason: '不適切表現の可能性',
    flaggedAt: '2026-06-25T16:30:00', aiConfidence: 0.87, status: 'pending',
  },
];

/** モックKPIデータ（直近6ヶ月） */
export const mockKpiData: KpiData[] = [
  { date: '2026-01', mau: 1200, dau: 350, checkins: 2800, newUsers: 400, activeBusinesses: 180, posts: 450 },
  { date: '2026-02', mau: 1800, dau: 520, checkins: 4100, newUsers: 600, activeBusinesses: 220, posts: 680 },
  { date: '2026-03', mau: 2500, dau: 710, checkins: 5600, newUsers: 700, activeBusinesses: 280, posts: 920 },
  { date: '2026-04', mau: 3200, dau: 890, checkins: 7200, newUsers: 700, activeBusinesses: 340, posts: 1100 },
  { date: '2026-05', mau: 4100, dau: 1050, checkins: 9000, newUsers: 900, activeBusinesses: 410, posts: 1350 },
  { date: '2026-06', mau: 5000, dau: 1300, checkins: 11200, newUsers: 900, activeBusinesses: 480, posts: 1600 },
];
