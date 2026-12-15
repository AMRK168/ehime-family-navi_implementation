import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import 'user_attribute_screen.dart';
import 'widgets/app_info_section.dart';
import 'widgets/business_link_tile.dart';
import 'widgets/data_reset_tile.dart';
import 'widgets/nickname_tile.dart';
import 'widgets/settings_section.dart';
import 'widgets/theme_mode_tile.dart';

/// S-14 設定(push 画面)。ポイント・通知・氏名・メールなどの項目は持たない。
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log(AnalyticsEvents.screenView, {
      AnalyticsKeys.screen: AnalyticsScreens.settings,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('設定')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const SettingsSection(title: '外観', children: [ThemeModeTile()]),
          SettingsSection(
            title: 'プロフィール(任意)',
            children: [
              const NicknameTile(),
              ListTile(
                leading: const Icon(Icons.family_restroom_outlined),
                title: const Text('利用者属性'),
                subtitle: const Text('家族構成・年代・市町村など(任意・匿名)'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    AppRouter.push(context, const UserAttributeScreen()),
              ),
            ],
          ),
          const SettingsSection(
            title: 'イベント掲載',
            children: [BusinessLinkTile()],
          ),
          const AppInfoSection(),
          const SettingsSection(title: 'データ', children: [DataResetTile()]),
        ],
      ),
    );
  }
}
