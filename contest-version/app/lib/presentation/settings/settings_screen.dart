import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/feature_flags.dart';
import '../../data/providers/app_providers.dart';
import '../../domain/models/notification_settings.dart';
import '../../domain/models/staff_code.dart';
import '../../domain/models/user_settings.dart';
import '../../services/crash_report_service.dart';
import 'family_edit_screen.dart';
import 'instagram_connect_screen.dart';
import 'preferences_screen.dart';

/// 設定画面
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(userSettingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('設定'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ─── アカウントステータス ───
          if (FeatureFlags.enableAccountTypes) ...[
            _buildSectionHeader(context, 'アカウント'),
            _buildAccountStatusTile(context, ref),
            const Divider(height: 32),
          ],

          // ─── 外観 ───
          _buildSectionHeader(context, '外観'),
          _buildColorThemeTile(context, ref, settings),
          _buildBrightnessTile(context, ref, settings),
          const Divider(height: 32),

          // ─── チェックイン ───
          _buildSectionHeader(context, 'チェックイン'),
          _buildCheckinMethodTile(context, ref, settings),
          const Divider(height: 32),

          // ─── 通知 ───
          _buildSectionHeader(context, '通知'),
          _buildNotificationFrequencyTile(context, ref, settings),
          _buildNotificationDayTile(context, ref),
          _buildNotificationTimeSlotTile(context, ref),
          const Divider(height: 32),

          // ─── ユーザー情報 ───
          _buildSectionHeader(context, 'ユーザー情報'),
          _buildNicknameTile(context, ref, settings),
          _buildRegionTile(context, ref, settings),
          _buildFamilyTile(context, ref),
          _buildPreferencesTile(context),
          _buildWelfareTile(context, settings),
          const Divider(height: 32),

          // ─── 関係者 ───
          _buildSectionHeader(context, '関係者'),
          ListTile(
            leading: const Icon(Icons.badge),
            title: const Text('関係者コード入力'),
            subtitle: Text(
              ref.watch(registeredStaffCodesProvider).isEmpty
                  ? '未登録'
                  : '${ref.watch(registeredStaffCodesProvider).length}件登録済み',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showStaffCodeDialog(context, ref),
          ),
          const Divider(height: 32),

          // ─── Instagram連携 ───
          if (FeatureFlags.enableInstagramSync) ...[
            _buildSectionHeader(context, 'SNS連携'),
            _buildInstagramTile(context, ref),
            const Divider(height: 32),
          ],

          // ─── アプリ情報 ───
          _buildSectionHeader(context, 'アプリ情報'),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('バージョン'),
            trailing: Text('3.1.0+4'),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('ライセンス'),
            onTap: () => showLicensePage(context: context),
          ),
          ListTile(
            leading: const Icon(Icons.bug_report),
            title: const Text('クラッシュログ'),
            subtitle: Text('${CrashReportService.logCount}件'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const _CrashLogScreen()),
              );
            },
          ),
          const Divider(height: 32),

          // ─── データリセット ───
          _buildSectionHeader(context, 'データリセット'),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text('データリセット'),
            subtitle: const Text('すべてのローカルデータを削除します'),
            onTap: () => _showResetConfirmation(context, ref),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
      ),
    );
  }

  /// アカウントステータス表示タイル
  Widget _buildAccountStatusTile(BuildContext context, WidgetRef ref) {
    final account = ref.watch(currentUserAccountProvider);
    return ListTile(
      leading: Text(
        account.statusBadge,
        style: const TextStyle(fontSize: 24),
      ),
      title: Text(account.statusLabel),
      subtitle: Text(account.accountMode.label),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        // ステータス詳細（現時点ではSnackBarで情報表示）
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '種別: ${account.accountType.label}\n'
              'モード: ${account.accountMode.label}'
              '${account.tier != null ? '\nティア: ${account.tier!.label}' : ''}',
            ),
          ),
        );
      },
    );
  }

  Widget _buildColorThemeTile(
      BuildContext context, WidgetRef ref, UserSettings settings) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: Color(settings.colorTheme.colorValue),
        radius: 16,
      ),
      title: const Text('カラーテーマ'),
      subtitle: Text(settings.colorTheme.label),
      onTap: () {
        showDialog(
          context: context,
          builder: (_) => SimpleDialog(
            title: const Text('カラーテーマ'),
            children: AppColorTheme.values.map((theme) {
              return SimpleDialogOption(
                onPressed: () {
                  ref.read(userSettingsProvider.notifier).state =
                      settings.copyWith(colorTheme: theme);
                  // カラーテーマを即時保存
                  ref.read(persistenceServiceProvider).saveColorTheme(theme);
                  Navigator.pop(context);
                },
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Color(theme.colorValue),
                      radius: 12,
                    ),
                    const SizedBox(width: 12),
                    Text(theme.label),
                    if (theme == settings.colorTheme)
                      const Padding(
                        padding: EdgeInsets.only(left: 8),
                        child: Icon(Icons.check, size: 18),
                      ),
                  ],
                ),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildBrightnessTile(
      BuildContext context, WidgetRef ref, UserSettings settings) {
    return SwitchListTile(
      secondary: Icon(settings.brightness == AppBrightness.dark
          ? Icons.dark_mode
          : Icons.light_mode),
      title: const Text('ダークモード'),
      value: settings.brightness == AppBrightness.dark,
      onChanged: (value) {
        final brightness = value ? AppBrightness.dark : AppBrightness.light;
        ref.read(userSettingsProvider.notifier).state = settings.copyWith(
          brightness: brightness,
        );
        // ダークモード設定を即時保存
        ref.read(persistenceServiceProvider).saveBrightness(brightness);
      },
    );
  }

  Widget _buildCheckinMethodTile(
      BuildContext context, WidgetRef ref, UserSettings settings) {
    return ListTile(
      leading: Icon(settings.defaultCheckinMethod == CheckinMethod.nfcTouch
          ? Icons.contactless
          : Icons.qr_code),
      title: const Text('デフォルトチェックイン方式'),
      subtitle: Text(
        settings.defaultCheckinMethod == CheckinMethod.nfcTouch
            ? 'NFCタッチ'
            : 'QR提示',
      ),
      trailing: SegmentedButton<CheckinMethod>(
        segments: const [
          ButtonSegment(
            value: CheckinMethod.nfcTouch,
            icon: Icon(Icons.contactless),
            label: Text('タッチ'),
          ),
          ButtonSegment(
            value: CheckinMethod.qrPresent,
            icon: Icon(Icons.qr_code),
            label: Text('QR'),
          ),
        ],
        selected: {settings.defaultCheckinMethod},
        onSelectionChanged: (selection) {
          ref.read(userSettingsProvider.notifier).state =
              settings.copyWith(defaultCheckinMethod: selection.first);
          // チェックイン方式を即時保存
          ref.read(persistenceServiceProvider).saveCheckinMethod(selection.first);
          // デフォルト変更時は一時切り替えもリセット
          ref.read(currentCheckinMethodProvider.notifier).state =
              selection.first;
        },
      ),
    );
  }

  Widget _buildNicknameTile(
      BuildContext context, WidgetRef ref, UserSettings settings) {
    return ListTile(
      leading: const Icon(Icons.person),
      title: const Text('ニックネーム'),
      subtitle: Text(
          settings.nickname.isEmpty ? '未設定' : settings.nickname),
      onTap: () {
        final controller = TextEditingController(text: settings.nickname);
        showDialog(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('ニックネーム'),
            content: TextField(
              controller: controller,
              decoration: const InputDecoration(
                hintText: 'ニックネームを入力',
                border: OutlineInputBorder(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: () {
                  final nickname = controller.text.trim();
                  ref.read(userSettingsProvider.notifier).state =
                      settings.copyWith(nickname: nickname);
                  // ニックネームを即時保存（ローカル）
                  ref.read(persistenceServiceProvider).saveNickname(nickname);
                  // サーバーにも同期（ベストエフォート）
                  final userId = ref.read(currentUserIdProvider);
                  ref.read(userSettingsSyncProvider).syncNickname(userId, nickname);
                  Navigator.pop(context);
                },
                child: const Text('保存'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRegionTile(
      BuildContext context, WidgetRef ref, UserSettings settings) {
    const regions = ['松山市', '今治市', '新居浜市', '宇和島市', '西条市', '四国中央市', 'その他'];
    return ListTile(
      leading: const Icon(Icons.location_on),
      title: const Text('地域'),
      subtitle: Text(settings.region.isEmpty ? '未設定' : settings.region),
      onTap: () {
        showDialog(
          context: context,
          builder: (_) => SimpleDialog(
            title: const Text('地域を選択'),
            children: regions.map((region) {
              return SimpleDialogOption(
                onPressed: () {
                  ref.read(userSettingsProvider.notifier).state =
                      settings.copyWith(region: region);
                  // 地域を即時保存（ローカル）
                  ref.read(persistenceServiceProvider).saveRegion(region);
                  // サーバーにも同期（ベストエフォート）
                  final userId = ref.read(currentUserIdProvider);
                  ref.read(userSettingsSyncProvider).syncRegion(userId, region);
                  Navigator.pop(context);
                },
                child: Text(region),
              );
            }).toList(),
          ),
        );
      },
    );
  }

  Widget _buildFamilyTile(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(familyProfileProvider);
    return ListTile(
      leading: const Icon(Icons.family_restroom),
      title: const Text('家族構成'),
      subtitle: Text('${profile.members.length}人'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const FamilyEditScreen()),
        );
      },
    );
  }

  /// AIおすすめ用プロフィール嗜好設定への遷移
  Widget _buildPreferencesTile(BuildContext context) {
    return ListTile(
      leading: const Icon(Icons.auto_awesome),
      title: const Text('AIおすすめ設定'),
      subtitle: const Text('興味・住所を設定してパーソナライズ'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const PreferencesScreen()),
        );
      },
    );
  }

  Widget _buildWelfareTile(BuildContext context, UserSettings settings) {
    final partner = settings.welfarePartner;
    return ListTile(
      leading: Icon(
        Icons.business,
        color: partner != null && partner.isActive
            ? Colors.green
            : Colors.grey,
      ),
      title: const Text('連携福利厚生会社'),
      subtitle: Text(
        partner != null && partner.isActive
            ? '${partner.companyName}（${partner.planName}）'
            : '連携なし',
      ),
      trailing: partner != null && partner.isActive
          ? Chip(
              label: const Text('連携中',
                  style: TextStyle(fontSize: 11, color: Colors.white)),
              backgroundColor: Colors.green,
            )
          : null,
    );
  }

  /// Instagram連携設定タイル
  /// InstagramConnectScreenへ遷移する。
  Widget _buildInstagramTile(BuildContext context, WidgetRef ref) {
    final isLinked = ref.watch(instagramLinkedProvider);
    final accountName = ref.watch(instagramAccountNameProvider);
    return ListTile(
      leading: Icon(
        Icons.camera_alt,
        color: isLinked ? Colors.purple : Colors.grey,
      ),
      title: const Text('Instagram連携'),
      subtitle: Text(
        isLinked ? '連携中: @$accountName' : '未連携',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const InstagramConnectScreen(),
          ),
        );
      },
    );
  }

  /// おすすめ通知頻度設定タイル
  Widget _buildNotificationFrequencyTile(
      BuildContext context, WidgetRef ref, UserSettings settings) {
    return ListTile(
      leading: const Icon(Icons.notifications_active),
      title: const Text('おすすめ通知'),
      subtitle: Text(_frequencyLabel(settings.recommendationFrequency)),
      trailing: DropdownButton<NotificationFrequency>(
        value: settings.recommendationFrequency,
        underline: const SizedBox(),
        items: const [
          DropdownMenuItem(
            value: NotificationFrequency.weekly,
            child: Text('週に1回'),
          ),
          DropdownMenuItem(
            value: NotificationFrequency.biweekly,
            child: Text('2週間に1回'),
          ),
          DropdownMenuItem(
            value: NotificationFrequency.off,
            child: Text('オフ'),
          ),
        ],
        onChanged: (value) {
          if (value != null) {
            ref.read(userSettingsProvider.notifier).state =
                settings.copyWith(recommendationFrequency: value);
            // おすすめ通知頻度を即時保存（NotificationSettings経由）
            // 注: recommendationFrequencyの変更もPersistenceServiceに保存
          }
        },
      ),
    );
  }

  /// 通知頻度のラベルを返す
  String _frequencyLabel(NotificationFrequency frequency) {
    switch (frequency) {
      case NotificationFrequency.weekly:
        return '週に1回';
      case NotificationFrequency.biweekly:
        return '2週間に1回';
      case NotificationFrequency.off:
        return 'オフ';
    }
  }

  /// 通知曜日設定タイル
  Widget _buildNotificationDayTile(BuildContext context, WidgetRef ref) {
    final notifSettings = ref.watch(notificationSettingsProvider);
    return ListTile(
      leading: const Icon(Icons.calendar_today),
      title: const Text('通知する曜日'),
      subtitle: Text(_dayLabel(notifSettings.dayOfWeek)),
      trailing: DropdownButton<int>(
        value: notifSettings.dayOfWeek,
        underline: const SizedBox(),
        items: List.generate(7, (index) {
          final day = index + 1; // 1=月曜〜7=日曜
          return DropdownMenuItem(
            value: day,
            child: Text(_dayLabel(day)),
          );
        }),
        onChanged: (value) {
          if (value != null) {
            ref.read(notificationSettingsProvider.notifier).state =
                notifSettings.copyWith(dayOfWeek: value);
          }
        },
      ),
    );
  }

  /// 通知時間帯設定タイル
  /// SegmentedButtonの横幅不足を防ぐため、subtitleの下に配置する形式に変更
  Widget _buildNotificationTimeSlotTile(BuildContext context, WidgetRef ref) {
    final notifSettings = ref.watch(notificationSettingsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          leading: const Icon(Icons.access_time),
          title: const Text('通知時間帯'),
          subtitle: Text(_timeSlotLabel(notifSettings.timeSlot)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<NotificationTimeSlot>(
            segments: const [
              ButtonSegment(value: NotificationTimeSlot.morning, label: Text('朝')),
              ButtonSegment(value: NotificationTimeSlot.afternoon, label: Text('昼')),
              ButtonSegment(value: NotificationTimeSlot.evening, label: Text('夕方')),
            ],
            selected: {notifSettings.timeSlot},
            onSelectionChanged: (selection) {
              ref.read(notificationSettingsProvider.notifier).state =
                  notifSettings.copyWith(timeSlot: selection.first);
            },
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// 曜日番号からラベルを返す（1=月曜〜7=日曜）
  String _dayLabel(int dayOfWeek) {
    const days = ['月曜日', '火曜日', '水曜日', '木曜日', '金曜日', '土曜日', '日曜日'];
    if (dayOfWeek >= 1 && dayOfWeek <= 7) {
      return days[dayOfWeek - 1];
    }
    return '不明';
  }

  /// 時間帯のラベルを返す
  String _timeSlotLabel(NotificationTimeSlot slot) {
    switch (slot) {
      case NotificationTimeSlot.morning:
        return '朝（9:00）';
      case NotificationTimeSlot.afternoon:
        return '昼（12:00）';
      case NotificationTimeSlot.evening:
        return '夕方（17:00）';
    }
  }

  /// データリセット確認ダイアログを表示する
  void _showResetConfirmation(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('データリセット'),
        content: const Text(
          'すべての設定・グループ・関係者コード・予約情報が削除されます。\nこの操作は取り消せません。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              try {
                // すべてのローカルデータを削除
                final persistence = ref.read(persistenceServiceProvider);
                await persistence.resetAll();
                // 全Providerをデフォルト状態にリセット
                ref.read(userSettingsProvider.notifier).state = const UserSettings();
                ref.read(reservedEventIdsProvider.notifier).reset();
                ref.read(registeredStaffCodesProvider.notifier).state = [];
                // 通知設定もリセット
                ref.read(notificationSettingsProvider.notifier).state = const NotificationSettings();
                // グループデータもリセット
                final groupService = ref.read(groupServiceProvider);
                groupService.resetGroups();
                ref.read(groupListRevisionProvider.notifier).state++;
                // グループメッセージ・投票もリセット
                ref.read(groupMessagesProvider.notifier).state = {};
                ref.read(groupPollsProvider.notifier).state = {};
                // イベント情報もリセット（主催者が編集した内容を戻す）
                final eventProv = ref.read(eventProviderInstance);
                await eventProv.resetEvents();
                ref.invalidate(eventsProvider);
                ref.invalidate(allEventsProvider);
              } catch (_) {
                // リセット中のエラーは無視して続行
              }
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('データをリセットしました')),
                );
              }
            },
            child: const Text('リセットする'),
          ),
        ],
      ),
    );
  }

  /// 関係者コード管理ダイアログ
  /// 登録済みコード一覧（削除可能）+ 新規追加
  void _showStaffCodeDialog(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (_) => _StaffCodeManageDialog(),
    );
  }
}

/// 関係者コード管理ダイアログ（StatefulWidget）
class _StaffCodeManageDialog extends ConsumerStatefulWidget {
  @override
  ConsumerState<_StaffCodeManageDialog> createState() => _StaffCodeManageDialogState();
}

class _StaffCodeManageDialogState extends ConsumerState<_StaffCodeManageDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final codes = ref.watch(registeredStaffCodesProvider);
    return AlertDialog(
      title: const Text('関係者コード管理'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 登録済みコード一覧
            if (codes.isNotEmpty) ...[
              const Text('登録済みコード:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 150),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: codes.length,
                  itemBuilder: (context, index) {
                    final staffCode = codes[index];
                    return ListTile(
                      dense: true,
                      leading: const Icon(Icons.badge, size: 20),
                      title: Text(staffCode.eventTitle, style: const TextStyle(fontSize: 13)),
                      subtitle: Text(staffCode.code, style: const TextStyle(fontSize: 11)),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                        onPressed: () {
                          final current = ref.read(registeredStaffCodesProvider);
                          ref.read(registeredStaffCodesProvider.notifier).state =
                              current.where((sc) => sc.code != staffCode.code).toList();
                          // 永続化
                          final persistence = ref.read(persistenceServiceProvider);
                          persistence.saveStaffCodes(
                            ref.read(registeredStaffCodesProvider).map((sc) => sc.code).toList(),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
              const Divider(),
            ],
            // 新規追加フィールド
            TextField(
              controller: _controller,
              decoration: const InputDecoration(
                hintText: '新しい関係者コードを入力',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('閉じる'),
        ),
        FilledButton(
          onPressed: () {
            final code = _controller.text.trim();
            if (code.isNotEmpty) {
              final staffCode = StaffCodeRegistry.validate(code);
              if (staffCode != null) {
                final current = ref.read(registeredStaffCodesProvider);
                if (!current.any((sc) => sc.code == code)) {
                  ref.read(registeredStaffCodesProvider.notifier).state = [
                    ...current,
                    staffCode,
                  ];
                  // 永続化
                  final persistence = ref.read(persistenceServiceProvider);
                  persistence.saveStaffCodes(
                    ref.read(registeredStaffCodesProvider).map((sc) => sc.code).toList(),
                  );
                }
                _controller.clear();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('「$code」を登録しました')),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('無効な関係者コードです'), backgroundColor: Colors.red),
                );
              }
            }
          },
          child: const Text('登録'),
        ),
      ],
    );
  }
}

/// クラッシュログ閲覧画面
/// 記録されたエラーログを新しい順に表示し、詳細を確認できる。
class _CrashLogScreen extends StatelessWidget {
  const _CrashLogScreen();

  @override
  Widget build(BuildContext context) {
    final logs = CrashReportService.logs.reversed.toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('クラッシュログ'),
        actions: [
          // 全ログをコピーするボタン
          if (logs.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.copy),
              tooltip: '全ログをコピー',
              onPressed: () {
                final allText = logs.map((l) => l.toString()).join('\n\n---\n\n');
                _copyToClipboard(context, allText);
              },
            ),
          if (logs.isNotEmpty)
            TextButton(
              onPressed: () {
                CrashReportService.clearLogs();
                Navigator.pop(context);
              },
              child: const Text('クリア'),
            ),
        ],
      ),
      body: logs.isEmpty
          ? const Center(
              child: Text('ログはありません',
                  style: TextStyle(color: Colors.grey)))
          : ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: logs.length,
              itemBuilder: (context, index) {
                final log = logs[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ExpansionTile(
                    title: Text(
                      log.error,
                      style: const TextStyle(fontSize: 13),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${log.timestamp.year}/${log.timestamp.month}/${log.timestamp.day} '
                      '${log.timestamp.hour}:${log.timestamp.minute.toString().padLeft(2, '0')}',
                      style:
                          TextStyle(fontSize: 11, color: Colors.grey.shade600),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.copy, size: 18),
                      tooltip: 'このログをコピー',
                      onPressed: () {
                        _copyToClipboard(context, log.toString());
                      },
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SelectableText(
                              log.toString(),
                              style: const TextStyle(
                                  fontSize: 11, fontFamily: 'monospace'),
                            ),
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                icon: const Icon(Icons.copy, size: 14),
                                label: const Text('コピー', style: TextStyle(fontSize: 12)),
                                onPressed: () {
                                  _copyToClipboard(context, log.toString());
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  /// クリップボードにコピーしてSnackBarで通知する
  void _copyToClipboard(BuildContext context, String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('クリップボードにコピーしました')),
    );
  }
}
