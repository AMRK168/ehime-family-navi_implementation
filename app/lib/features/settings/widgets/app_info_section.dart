import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router.dart';
import '../../common/format/date_format.dart';
import '../settings_providers.dart';
import 'crash_log_page.dart';
import 'privacy_policy_page.dart';
import 'settings_section.dart';

/// アプリ情報(バージョン・ライセンス・クラッシュログ・プライバシーポリシー)。
class AppInfoSection extends ConsumerWidget {
  const AppInfoSection({super.key});

  static const String _appName = 'えひめファミリーナビ';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(appVersionProvider);
    final versionText = version.when(
      data: (v) => v,
      loading: () => '取得中…',
      error: (_, _) => kNoValue,
    );
    return SettingsSection(
      title: 'アプリ情報',
      children: [
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('バージョン'),
          subtitle: Text(versionText),
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: const Text('ライセンス'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showLicensePage(
            context: context,
            applicationName: _appName,
            applicationVersion: version.value,
          ),
        ),
        ListTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: const Text('クラッシュログ'),
          subtitle: const Text('端末内にのみ保存されます'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => AppRouter.push(context, const CrashLogPage()),
        ),
        ListTile(
          leading: const Icon(Icons.privacy_tip_outlined),
          title: const Text('プライバシーポリシー'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => AppRouter.push(context, const PrivacyPolicyPage()),
        ),
      ],
    );
  }
}
