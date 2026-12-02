import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/feature_flags.dart';
import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../bulletin/event_detail_screen.dart';
import '../search/keyword_search_screen.dart';
import '../search/map_search_screen.dart';
import '../search/recommend_search_screen.dart';
import '../search/date_search_screen.dart';

/// 検索方法の定義
enum SearchMethod {
  keyword, // キーワード検索
  map, // なぞって探す（地図検索）
  recommend, // おすすめ検索
  date, // 日付で絞る
}

/// 検索方法選択画面（ホーム画面）
/// 上部にオススメ新着・ポイント表示・ポイント交換候補を配置し、
/// スクロール下部に4つの検索方法をカード形式（2x2 Grid）で表示する。
class SearchMethodScreen extends ConsumerWidget {
  const SearchMethodScreen({super.key});

  /// 検索方法のメタ情報（アイコン、ラベル、説明）
  static const List<Map<String, dynamic>> _searchMethods = [
    {
      'method': SearchMethod.keyword,
      'icon': Icons.search,
      'label': 'キーワードで探す',
      'description': 'テキスト・ジャンルから検索',
      'color': Color(0xFF7B61FF),
    },
    {
      'method': SearchMethod.map,
      'icon': Icons.map_outlined,
      'label': 'なぞって探す',
      'description': '地図上で範囲を指定',
      'color': Color(0xFF4DACF7),
    },
    {
      'method': SearchMethod.recommend,
      'icon': Icons.auto_awesome,
      'label': 'おすすめ',
      'description': 'AIがあなたに提案',
      'color': Color(0xFF9C27B0),
    },
    {
      'method': SearchMethod.date,
      'icon': Icons.calendar_month,
      'label': '日付で絞る',
      'description': 'カレンダーから探す',
      'color': Color(0xFFFF7B6B),
    },
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEDE8FF), Color(0xFFFFF0F5), Color(0xFFF8F6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.4, 1.0],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),

                // ─── 1. オススメ新着セクション ───
                _buildRecommendedSection(context, ref),
                const SizedBox(height: 20),

                // ─── 2. ガイドカード風見出し ───
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFFF0ECF8),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      // 道標イラスト画像
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.asset(
                          'assets/images/画像1.png',
                          width: 56,
                          height: 56,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 14),
                      // テキスト
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '目的に合わせて探してみよう',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1A1A2E),
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'いろいろな方法で\nイベントを見つけられます',
                              style: TextStyle(
                                fontSize: 12,
                                color: Color(0xFF9898B0),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // シェブロン削除済み
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // ─── 3. 検索カード2x2グリッド ───
                _buildSearchGrid(context),
                const SizedBox(height: 20),

                // ─── 4. ポイント表示 ───
                _buildPointCard(context, ref),
                const SizedBox(height: 16),

                // ─── 5. ポイント交換候補 ───
                _buildPointExchangeSection(context),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// オススメ新着セクション（画像通り）
  Widget _buildRecommendedSection(BuildContext context, WidgetRef ref) {
    final eventsAsync = ref.watch(eventsProvider);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF0ECF8), width: 1),
      ),
      child: Column(
        children: [
          // ヘッダー
          Row(
            children: [
              const Icon(
                Icons.auto_awesome,
                color: Color(0xFF7B61FF),
                size: 18,
              ),
              const SizedBox(width: 6),
              const Text(
                'オススメ新着',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF7B61FF),
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () {},
                child: const Row(
                  children: [
                    Text(
                      'もっと見る',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF7B61FF),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(width: 2),
                    Icon(
                      Icons.arrow_forward,
                      size: 12,
                      color: Color(0xFF7B61FF),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // イベントリスト
          eventsAsync.when(
            data: (events) {
              final display = events.take(3).toList();
              return Column(
                children: display.map((event) {
                  final month = event.dateTime.month;
                  final day = event.dateTime.day;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: GestureDetector(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => EventDetailScreen(event: event),
                          ),
                        );
                      },
                      child: Row(
                        children: [
                          // 日付バッジ
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F0FF),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(
                                  0xFF7B61FF,
                                ).withValues(alpha: 0.3),
                              ),
                            ),
                            child: Text(
                              '$month/$day',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF7B61FF),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              event.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: Colors.grey,
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              );
            },
            loading: () => const SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => const Text('読み込みエラー'),
          ),
        ],
      ),
    );
  }

  /// 2x2 検索グリッド（画像通り）
  Widget _buildSearchGrid(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.6,
      children: [
        _searchCard(
          icon: Icons.search,
          gradientColors: const [Color(0xFFF0ECFF), Color(0xFFE8E0FF)],
          iconGradient: const [Color(0xFF7B61FF), Color(0xFFB48CFF)],
          label: 'キーワードで探す',
          desc: 'テスト・ジャンルから検索',
          onTap: () => _navigateToSearch(context, SearchMethod.keyword),
        ),
        _searchCard(
          icon: Icons.map_outlined,
          gradientColors: const [Color(0xFFECF6FF), Color(0xFFD8EEFF)],
          iconGradient: const [Color(0xFF4DACF7), Color(0xFF82C8FF)],
          label: 'なぞって探す',
          desc: '地図上で範囲を指定',
          onTap: () => _navigateToSearch(context, SearchMethod.map),
        ),
        _searchCard(
          icon: Icons.auto_awesome,
          gradientColors: const [Color(0xFFF5ECFF), Color(0xFFECDEFF)],
          iconGradient: const [Color(0xFF9C27B0), Color(0xFFCE93D8)],
          label: 'おすすめ',
          desc: 'AIがあなたに提案',
          onTap: () => _navigateToSearch(context, SearchMethod.recommend),
        ),
        _searchCard(
          icon: Icons.calendar_month,
          gradientColors: const [Color(0xFFFFF0EC), Color(0xFFFFE4DE)],
          iconGradient: const [Color(0xFFFF7B6B), Color(0xFFFF9BAB)],
          label: '日付で絞る',
          desc: 'カレンダーから探す',
          onTap: () => _navigateToSearch(context, SearchMethod.date),
        ),
      ],
    );
  }

  Widget _searchCard({
    required IconData icon,
    required List<Color> gradientColors,
    required List<Color> iconGradient,
    required String label,
    required String desc,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: gradientColors,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                gradient: LinearGradient(
                  colors: iconGradient,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Icon(icon, color: Colors.white, size: 20),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            Text(
              desc,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ],
        ),
      ),
    );
  }

  /// ポイントカード（画像通り）
  Widget _buildPointCard(BuildContext context, WidgetRef ref) {
    final balanceAsync = ref.watch(pointBalanceProvider);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xFFF5F0FF), Color(0xFFFFF0F5)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: const Color(0xFFF0ECF8), width: 1),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '保有ポイント',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 4),
                balanceAsync.when(
                  data: (balance) => Text(
                    '$balance pt',
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF7B61FF),
                    ),
                  ),
                  loading: () =>
                      const Text('...', style: TextStyle(fontSize: 32)),
                  error: (_, __) => const Text(
                    '0 pt',
                    style: TextStyle(fontSize: 32, color: Color(0xFF7B61FF)),
                  ),
                ),
              ],
            ),
          ),
          // コインイラスト画像
          Image.asset(
            'assets/images/coin_stack.png',
            width: 70,
            height: 70,
            fit: BoxFit.contain,
          ),
        ],
      ),
    );
  }

  /// 単一コインウィジェット（光沢・影・エッジ表現付き）
  Widget _buildSingleCoin({
    required double size,
    required List<Color> gradientColors,
    required double shadowOpacity,
    required bool showP,
    bool hasHighlight = false,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        // エッジ（縁の明るい色）
        border: Border.all(
          color: gradientColors.first.withValues(alpha: 0.6),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF7B61FF).withValues(alpha: shadowOpacity),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Stack(
        children: [
          // ハイライト（左上の光沢）
          if (hasHighlight)
            Positioned(
              top: 3,
              left: 5,
              child: Container(
                width: size * 0.35,
                height: size * 0.2,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: Colors.white.withValues(alpha: 0.25),
                ),
              ),
            ),
          // P マーク
          if (showP)
            Center(
              child: Text(
                'P',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: size * 0.42,
                  fontWeight: FontWeight.w900,
                  shadows: const [
                    Shadow(
                      color: Color(0x33000000),
                      blurRadius: 2,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// ポイント交換候補セクション（画像通り）
  Widget _buildPointExchangeSection(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            const Text(
              'ポイント交換候補',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF7B61FF),
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap: () {},
              child: const Row(
                children: [
                  Text(
                    'もっと見る',
                    style: TextStyle(
                      fontSize: 12,
                      color: Color(0xFF7B61FF),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  SizedBox(width: 2),
                  Icon(Icons.arrow_forward, size: 12, color: Color(0xFF7B61FF)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _exchangeItem(
          icon: Icons.card_giftcard,
          iconColor: Colors.orange,
          title: '地域商品券 500円分',
          points: '500pt',
        ),
        _exchangeItem(
          icon: Icons.confirmation_number,
          iconColor: Colors.red,
          title: '体験施設割引クーポン',
          points: '300pt',
        ),
      ],
    );
  }

  Widget _exchangeItem({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String points,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF0ECF8), width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  points,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, size: 20, color: Colors.grey),
        ],
      ),
    );
  }

  /// ポイント表示ウィジェット
  Widget _buildPointDisplay(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final balanceAsync = ref.watch(pointBalanceProvider);
        return Center(
          child: Column(
            children: [
              Text(
                'ポイント',
                style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 4),
              balanceAsync.when(
                data: (balance) => Text(
                  '$balance pt',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade700,
                  ),
                ),
                loading: () => Text(
                  '--- pt',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade700,
                  ),
                ),
                error: (_, __) => Text(
                  '0 pt',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: Colors.orange.shade700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// ポイント交換候補小窓
  Widget _buildPointExchangeWindow(BuildContext context) {
    final exchangeItems = [
      {'label': '地域商品券 500円分', 'cost': '500pt'},
      {'label': '体験施設割引クーポン', 'cost': '300pt'},
      {'label': '道後温泉入浴チケット', 'cost': '800pt'},
      {'label': 'みかんジュースセット', 'cost': '200pt'},
    ];

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ヘッダー
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(9),
              ),
            ),
            child: Text(
              'ポイント交換候補',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: Colors.green.shade700,
              ),
            ),
          ),
          // 交換品リスト
          ...exchangeItems.map((item) {
            return InkWell(
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const _PointExchangePlaceholderScreen(),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.card_giftcard,
                      size: 20,
                      color: Colors.green.shade600,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['label']!,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            item['cost']!,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: 18,
                      color: Colors.grey.shade400,
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  /// 選択された検索方法に対応する画面へ遷移する
  void _navigateToSearch(BuildContext context, SearchMethod method) {
    switch (method) {
      case SearchMethod.keyword:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const KeywordSearchScreen()),
        );
        break;
      case SearchMethod.map:
        if (FeatureFlags.enableMapSearch) {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const MapSearchScreen()),
          );
        } else {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('準備中です')));
        }
        break;
      case SearchMethod.recommend:
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => const RecommendSearchScreen(),
          ),
        );
        break;
      case SearchMethod.date:
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const DateSearchScreen()),
        );
        break;
    }
  }
}

/// 検索方法パネル（収納可能 — ExpansionTile）
/// 初期状態では閉じており、タップで開く。
class _SearchMethodExpansion extends StatelessWidget {
  final void Function(SearchMethod) onSearch;

  const _SearchMethodExpansion({required this.onSearch});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ExpansionTile(
        initiallyExpanded: false,
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        title: Row(
          children: [
            Icon(Icons.search, size: 18, color: Colors.grey.shade600),
            const SizedBox(width: 8),
            Text(
              '↓ スクロールして検索',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
            ),
          ],
        ),
        children: [
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.1,
            padding: const EdgeInsets.only(bottom: 8),
            children: SearchMethodScreen._searchMethods.map((item) {
              return _SearchMethodCard(
                method: item['method'] as SearchMethod,
                icon: item['icon'] as IconData,
                label: item['label'] as String,
                description: item['description'] as String,
                color: item['color'] as Color,
                onTap: () => onSearch(item['method'] as SearchMethod),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

/// 検索方法カードウィジェット
/// 各検索方法をアイコン・ラベル・説明テキスト付きで表示する。
class _SearchMethodCard extends StatelessWidget {
  final SearchMethod method;
  final IconData icon;
  final String label;
  final String description;
  final Color color;
  final VoidCallback onTap;

  const _SearchMethodCard({
    required this.method,
    required this.icon,
    required this.label,
    required this.description,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // アイコン表示
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 32, color: color),
              ),
              const SizedBox(height: 12),
              // ラベル
              Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              // 説明テキスト
              Text(
                description,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: Colors.grey.shade600),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// オススメ新着情報の小窓ウィジェット
/// ホーム画面の一部として固定高さで表示。内部はスクロール可能。
/// 右上に拡大ボタン、各イベントタップでイベント詳細へ遷移。
class _RecommendedEventsWindow extends StatelessWidget {
  final WidgetRef ref;

  const _RecommendedEventsWindow({required this.ref});

  @override
  Widget build(BuildContext context) {
    final eventProvider = ref.watch(eventProviderInstance);

    return FutureBuilder(
      future: eventProvider
          .getEventDetail('event_001')
          .then(
            (_) => Future.wait([
              eventProvider.getEventDetail('event_001'),
              eventProvider.getEventDetail('event_003'),
              eventProvider.getEventDetail('event_005'),
              eventProvider.getEventDetail('event_007'),
              eventProvider.getEventDetail('event_009'),
            ]),
          ),
      builder: (context, snapshot) {
        // サーバーから取得したイベントデータを使用
        final List<Map<String, String>> recommendedEvents;
        if (snapshot.hasData && snapshot.data != null) {
          final events = snapshot.data as List<dynamic>;
          recommendedEvents = events
              .where((e) => e != null)
              .map(
                (e) => {
                  'id': (e.id ?? '') as String,
                  'title': (e.title ?? '') as String,
                  'date': '',
                },
              )
              .toList();
        } else {
          recommendedEvents = [];
        }

        if (recommendedEvents.isEmpty && !snapshot.hasData) {
          return Container(
            height: 120,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: Text(
                'おすすめイベントを読み込み中...',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
          );
        }

        if (recommendedEvents.isEmpty) {
          return Container(
            height: 120,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: Text(
                'おすすめイベントはありません',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
          );
        }

        return Container(
          height: 120,
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              // ヘッダー
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(9),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome,
                      size: 14,
                      color: const Color(0xFF7B61FF),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'オススメ新着',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF7B61FF),
                      ),
                    ),
                    const Spacer(),
                    // 拡大表示ボタン
                    GestureDetector(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => _RecommendedEventsFullScreen(
                              events: recommendedEvents,
                            ),
                          ),
                        );
                      },
                      child: Icon(
                        Icons.open_in_full,
                        size: 16,
                        color: Colors.orange.shade700,
                      ),
                    ),
                  ],
                ),
              ),
              // スクロール可能なイベントリスト
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  itemCount: recommendedEvents.length,
                  itemBuilder: (context, index) {
                    final event = recommendedEvents[index];
                    return GestureDetector(
                      onTap: () => _navigateToEventDetail(context, event),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Text(
                              event['date']!,
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade600,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                event['title']!,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.blue,
                                  decoration: TextDecoration.underline,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _navigateToEventDetail(BuildContext context, Map<String, String> event) {
    // イベント詳細画面に遷移（LocaLensと同じラッパーパターン）
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _EventDetailFromId(
          eventId: event['id']!,
          eventTitle: event['title']!,
          ref: ref,
        ),
      ),
    );
  }
}

/// イベントIDからEventDetailScreenを表示するラッパー
class _EventDetailFromId extends ConsumerWidget {
  final String eventId;
  final String eventTitle;
  final WidgetRef ref;

  const _EventDetailFromId({
    required this.eventId,
    required this.eventTitle,
    required this.ref,
  });

  @override
  Widget build(BuildContext context, WidgetRef widgetRef) {
    final eventProvider = widgetRef.watch(eventProviderInstance);

    return FutureBuilder<EventDetail>(
      future: eventProvider.getEventDetail(eventId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            appBar: AppBar(title: Text(eventTitle)),
            body: const Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasData) {
          final detail = snapshot.data!;
          final event = Event(
            id: detail.id,
            title: detail.title,
            category: detail.category,
            sponsorId: detail.sponsorId,
            requiresReservation: detail.requiresReservation,
            dateTime: detail.dateTime,
            location: detail.location,
          );
          return EventDetailScreen(event: event);
        }

        return Scaffold(
          appBar: AppBar(title: Text(eventTitle)),
          body: const Center(child: Text('イベント情報を取得できませんでした')),
        );
      },
    );
  }
}

/// オススメ新着情報の拡大表示画面
class _RecommendedEventsFullScreen extends ConsumerWidget {
  final List<Map<String, String>> events;

  const _RecommendedEventsFullScreen({required this.events});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('オススメ新着情報'), centerTitle: true),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: events.length,
        itemBuilder: (context, index) {
          final event = events[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Colors.orange.shade100,
                child: Icon(Icons.event, color: Colors.orange.shade700),
              ),
              title: Text(
                event['title']!,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('開催日: ${event['date']}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => _EventDetailFromId(
                      eventId: event['id']!,
                      eventTitle: event['title']!,
                      ref: ref,
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// ポイント交換プレースホルダー画面
class _PointExchangePlaceholderScreen extends StatelessWidget {
  const _PointExchangePlaceholderScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ポイント交換'), centerTitle: true),
      body: const Center(
        child: Text(
          'ポイント交換（準備中）',
          style: TextStyle(fontSize: 18, color: Colors.grey),
        ),
      ),
    );
  }
}
