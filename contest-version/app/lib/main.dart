import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config/feature_flags.dart';
import 'config/app_theme.dart';
import 'data/aws/auth_service.dart';
import 'data/providers/app_providers.dart';
import 'data/sqlite/sqlite_event_provider.dart';
import 'data/sqlite/sqlite_persistence_service.dart';
import 'domain/models/staff_code.dart';
import 'domain/models/notification_settings.dart';
import 'domain/models/user_settings.dart';
import 'presentation/auth/auth_screen.dart';
import 'presentation/home/home_screen.dart';
import 'presentation/home/search_method_screen.dart';
import 'presentation/schedule/schedule_screen.dart';
import 'presentation/chat/group_list_screen.dart';
import 'presentation/bulletin/bulletin_screen.dart';
import 'presentation/qr/qr_screen.dart';
import 'presentation/settings/settings_screen.dart';
import 'presentation/staff/staff_screen.dart';
import 'services/crash_report_service.dart';
import 'services/notification_service.dart';
import 'services/persistence_service.dart';

void main() {
  // Dart非同期エラーのキャッチ
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      // Flutterフレームワークのエラーハンドラー
      FlutterError.onError = (FlutterErrorDetails details) {
        CrashReportService.recordError(
          details.exception,
          details.stack,
          context: details.context?.toString(),
        );
        // デフォルトのエラー表示も維持
        FlutterError.presentError(details);
      };

      await initializeDateFormatting('ja_JP', null);

      // 通知プラグインの初期化
      await NotificationService.initialize();

      // SQLite初期化（FeatureFlagsで有効な場合）
      SqliteEventProvider? sqliteEventProv;
      SqlitePersistenceService? sqlitePersistence;
      if (FeatureFlags.enableSqlite) {
        sqliteEventProv = SqliteEventProvider();
        await sqliteEventProv.initialize();

        sqlitePersistence = SqlitePersistenceService();
        await sqlitePersistence.initialize();
      }

      // SharedPreferences の初期化（SQLite無効時 or 既存互換用）
      final prefs = await SharedPreferences.getInstance();
      final persistenceService = PersistenceService(prefs);

      // AWSフィーチャーフラグをSharedPreferencesからロード
      await FeatureFlags.loadAwsFlags(prefs);

      runApp(
        ProviderScope(
          overrides: [
            persistenceServiceProvider.overrideWithValue(persistenceService),
            sharedPreferencesProvider.overrideWithValue(prefs),
            // SQLite有効時はSQLiteプロバイダーをオーバーライド
            if (FeatureFlags.enableSqlite && sqliteEventProv != null)
              sqliteEventProvider.overrideWithValue(sqliteEventProv),
            if (FeatureFlags.enableSqlite && sqlitePersistence != null)
              sqlitePersistenceProvider.overrideWithValue(sqlitePersistence),
          ],
          child: const EhimeFamilyNaviApp(),
        ),
      );
    },
    (error, stackTrace) {
      // Dart非同期エラーをクラッシュレポートに記録
      CrashReportService.recordError(
        error,
        stackTrace,
        context: 'runZonedGuarded',
      );
    },
  );
}

/// えひめファミリーナビ メインアプリ
class EhimeFamilyNaviApp extends ConsumerStatefulWidget {
  const EhimeFamilyNaviApp({super.key});

  @override
  ConsumerState<EhimeFamilyNaviApp> createState() => _EhimeFamilyNaviAppState();
}

class _EhimeFamilyNaviAppState extends ConsumerState<EhimeFamilyNaviApp> {
  /// 認証状態（null = 確認中, true = 認証済み, false = 未認証）
  bool? _isAuthenticated;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initAuth();
      _restoreSettings();
    });
  }

  /// 認証状態を初期化し、変更を監視する
  void _initAuth() {
    final authService = ref.read(authServiceProvider);

    // authStateChangesストリームを監視
    _authSubscription = authService.authStateChanges.listen((state) {
      if (!mounted) return;
      setState(() {
        switch (state) {
          case AuthState.authenticated:
            _isAuthenticated = true;
          case AuthState.unauthenticated:
            _isAuthenticated = false;
          case AuthState.loading:
            // loading中は現状を維持（初回はnullのまま）
            break;
        }
      });
    });

    // 保存済みセッションの復元を試行
    authService.restoreSession();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  /// 永続化サービスから保存済み設定を復元する
  void _restoreSettings() {
    final persistence = ref.read(persistenceServiceProvider);
    // UserSettings復元
    final restoredSettings = persistence.restoreSettings();
    ref.read(userSettingsProvider.notifier).state = restoredSettings;
    // NotificationSettings復元
    final restoredNotification = persistence.restoreNotificationSettings();
    ref.read(notificationSettingsProvider.notifier).state =
        restoredNotification;
    // グループ復元
    final restoredGroups = persistence.restoreGroups();
    if (restoredGroups.isNotEmpty) {
      final groupService = ref.read(groupServiceProvider);
      groupService.restoreFromList(restoredGroups);
      ref.read(groupListRevisionProvider.notifier).state++;
    }
    // 関係者コード復元
    final restoredCodes = persistence.restoreStaffCodes();
    if (restoredCodes.isNotEmpty) {
      final validCodes = restoredCodes
          .map((code) => StaffCodeRegistry.validate(code))
          .where((sc) => sc != null)
          .cast<StaffCode>()
          .toList();
      ref.read(registeredStaffCodesProvider.notifier).state = validCodes;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(userSettingsProvider);
    final brightness = settings.brightness == AppBrightness.dark
        ? Brightness.dark
        : Brightness.light;

    // 通知設定の変更を自動検知して保存
    ref.listen<NotificationSettings>(notificationSettingsProvider, (
      previous,
      next,
    ) {
      if (previous != next) {
        ref.read(persistenceServiceProvider).saveNotificationSettings(next);
        // サーバーにも同期（ベストエフォート）
        final userId = ref.read(currentUserIdProvider);
        ref
            .read(userSettingsSyncProvider)
            .syncNotificationSettings(userId, next);
      }
    });

    // おすすめ通知頻度（UserSettings内）の変更も保存
    ref.listen<UserSettings>(userSettingsProvider, (previous, next) {
      if (previous != null &&
          previous.recommendationFrequency != next.recommendationFrequency) {
        // UserSettings自体は各画面で個別保存しているが、
        // recommendationFrequencyだけ漏れているためここで補完
        ref
            .read(persistenceServiceProvider)
            .saveNotificationSettings(ref.read(notificationSettingsProvider));
      }
    });

    // 関係者コードの変更を自動保存
    ref.listen<List<StaffCode>>(registeredStaffCodesProvider, (previous, next) {
      ref
          .read(persistenceServiceProvider)
          .saveStaffCodes(next.map((sc) => sc.code).toList());
    });

    // グループリスト変更時に自動保存
    ref.listen<int>(groupListRevisionProvider, (previous, next) {
      final groupService = ref.read(groupServiceProvider);
      ref.read(persistenceServiceProvider).saveGroups(groupService.allGroups);
    });

    // 認証状態に応じた画面選択
    Widget home;
    if (_isAuthenticated == null) {
      // セッション確認中: ローディング表示
      home = const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFFF8C00)),
        ),
      );
    } else if (_isAuthenticated == true) {
      home = const MainNavigation();
    } else {
      home = AuthScreen(
        onAuthenticated: () {
          setState(() {
            _isAuthenticated = true;
          });
        },
      );
    }

    return MaterialApp(
      title: 'えひめファミリーナビ',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(brightness: brightness),
      home: home,
    );
  }
}

/// メインナビゲーション（BottomNavigationBar）
class MainNavigation extends ConsumerStatefulWidget {
  const MainNavigation({super.key});

  @override
  ConsumerState<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends ConsumerState<MainNavigation> {
  int _currentIndex = 0;

  // BulletinScreen のスクロール制御用
  final _bulletinScrollController = ScrollController();

  List<Widget> get _screens => [
    FeatureFlags.enableSearchRedesign
        ? const SearchMethodScreen()
        : const HomeScreen(),
    const ScheduleScreen(),
    const GroupListScreen(),
    BulletinScreen(scrollController: _bulletinScrollController),
    if (FeatureFlags.enableQrCode) const QrScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final staffCodes = ref.watch(registeredStaffCodesProvider);
    final hasStaffAccess = staffCodes.isNotEmpty;

    return Scaffold(
      appBar: (_currentIndex == 0)
          ? AppBar(
              title: GestureDetector(
                onLongPress: () => _showAdminCheckinQr(context),
                child: const Text('えひめファミリーナビ'),
              ),
              centerTitle: true,
              actions: [
                // 関係者コードが登録されている場合のみ表示
                if (hasStaffAccess)
                  IconButton(
                    icon: const Icon(Icons.badge),
                    tooltip: '関係者',
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const StaffScreen()),
                      );
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.settings),
                  tooltip: '設定',
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    );
                  },
                ),
              ],
            )
          : null,
      body: _screens[_currentIndex],
      bottomNavigationBar: _BalloonNavBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          // LocaLensタブ（index 3）を再タップした場合: 最上部へスクロール＋更新
          if (index == 3 && _currentIndex == 3) {
            if (_bulletinScrollController.hasClients) {
              _bulletinScrollController.animateTo(
                0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
              );
            }
            ref.invalidate(postsProvider);
          }
          setState(() {
            _currentIndex = index;
          });
        },
      ),
    );
  }

  void _showAdminCheckinQr(BuildContext context) {
    // TODO: サーバー側トークン生成APIに差し替え
    // 現在は固定デモ用URI（本番ではサーバーから日次トークンを取得する）
    final uri = 'ehime-navi://checkin/sp_001/demo_token';
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.admin_panel_settings, color: Colors.orange.shade700),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('管理者デモ', style: TextStyle(fontSize: 18)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '本日のチェックインQR',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.orange.shade700,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: QrImageView(
                data: uri,
                version: QrVersions.auto,
                size: 200,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '⚠️ このQRは本日のみ有効\n翌日には自動で無効になります',
              style: TextStyle(fontSize: 12, color: Colors.red.shade600),
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('閉じる'),
          ),
        ],
      ),
    );
  }
}

// ─── 風船型ナビゲーションバー ─────────────────────────────────────────

/// 風船が動く遊び心のあるデザインのボトムナビゲーション
/// 選択すると風船がふわっと浮かぶアニメーション付き
class _BalloonNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _BalloonNavBar({required this.currentIndex, required this.onTap});

  static const _items = [
    _BalloonTabItem(icon: Icons.home, label: 'ホーム', color: Color(0xFFFF8A9B)),
    _BalloonTabItem(
      icon: Icons.calendar_month,
      label: 'スケジュール',
      color: Color(0xFF7BB8E8),
    ),
    _BalloonTabItem(
      icon: Icons.people,
      label: 'グループ',
      color: Color(0xFFFFCC4D),
    ),
    _BalloonTabItem(
      icon: Icons.camera_alt,
      label: 'LocaLens',
      color: Color(0xFF7BC67E),
    ),
    _BalloonTabItem(
      icon: Icons.check_circle,
      label: 'チェックイン',
      color: Color(0xFFB48CFF),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final itemCount = FeatureFlags.enableQrCode ? 5 : 4;
    return Container(
      height: 100,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(itemCount, (index) {
          final item = _items[index];
          final isSelected = currentIndex == index;
          return GestureDetector(
            onTap: () => onTap(index),
            behavior: HitTestBehavior.opaque,
            child: _BalloonTabWidget(item: item, isSelected: isSelected),
          );
        }),
      ),
    );
  }
}

class _BalloonTabItem {
  final IconData icon;
  final String label;
  final Color color;

  const _BalloonTabItem({
    required this.icon,
    required this.label,
    required this.color,
  });
}

/// 単一の風船タブウィジェット（アニメーション付き）
class _BalloonTabWidget extends StatefulWidget {
  final _BalloonTabItem item;
  final bool isSelected;

  const _BalloonTabWidget({required this.item, required this.isSelected});

  @override
  State<_BalloonTabWidget> createState() => _BalloonTabWidgetState();
}

class _BalloonTabWidgetState extends State<_BalloonTabWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _floatAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _floatAnimation = Tween<double>(
      begin: 0,
      end: -8,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    if (widget.isSelected) _controller.forward();
  }

  @override
  void didUpdateWidget(_BalloonTabWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isSelected && !oldWidget.isSelected) {
      _controller.forward();
    } else if (!widget.isSelected && oldWidget.isSelected) {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _floatAnimation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, _floatAnimation.value),
          child: child,
        );
      },
      child: SizedBox(
        width: 68,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 風船部分
            CustomPaint(
              painter: _BalloonPainter(
                color: widget.item.color,
                isSelected: widget.isSelected,
              ),
              child: Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                child: Icon(widget.item.icon, color: Colors.white, size: 22),
              ),
            ),
            const SizedBox(height: 4),
            // ラベル
            Text(
              widget.item.label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: widget.isSelected
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: widget.isSelected
                    ? widget.item.color
                    : const Color(0xFF9898B0),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            // 選択インジケーター（赤い下線）
            const SizedBox(height: 2),
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              height: 3,
              width: widget.isSelected ? 20 : 0,
              decoration: BoxDecoration(
                color: widget.item.color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 風船の形を描画するCustomPainter
class _BalloonPainter extends CustomPainter {
  final Color color;
  final bool isSelected;

  _BalloonPainter({required this.color, required this.isSelected});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final center = Offset(size.width / 2, size.height / 2 - 2);
    final radius = size.width / 2 - 2;

    // 風船の本体（楕円）
    canvas.drawOval(
      Rect.fromCenter(center: center, width: radius * 2, height: radius * 2.2),
      paint,
    );

    // 風船の結び目（下部の三角）
    final knotPath = Path()
      ..moveTo(center.dx - 3, center.dy + radius * 1.05)
      ..lineTo(center.dx + 3, center.dy + radius * 1.05)
      ..lineTo(center.dx, center.dy + radius * 1.3)
      ..close();
    canvas.drawPath(knotPath, paint);

    // 風船の紐
    final stringPaint = Paint()
      ..color = color.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final stringPath = Path()
      ..moveTo(center.dx, center.dy + radius * 1.3)
      ..cubicTo(
        center.dx - 3,
        center.dy + radius * 1.5,
        center.dx + 3,
        center.dy + radius * 1.7,
        center.dx,
        center.dy + radius * 1.9,
      );
    canvas.drawPath(stringPath, stringPaint);

    // 光沢（左上のハイライト）
    final highlightPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.fill;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(center.dx - radius * 0.3, center.dy - radius * 0.3),
        width: radius * 0.5,
        height: radius * 0.35,
      ),
      highlightPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BalloonPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.isSelected != isSelected;
  }
}
