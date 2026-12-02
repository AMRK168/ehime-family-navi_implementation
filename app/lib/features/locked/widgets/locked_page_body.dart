import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/main_navigation_providers.dart';
import '../../../core/analytics/analytics_events.dart';
import '../../../core/analytics/analytics_service.dart';
import '../../common/widgets/tab_shown_listener.dart';
import 'alt_app_launcher.dart';

/// 封鎖ページ(S-12 / S-13)の共通レイアウト。API は呼ばない。
///
/// - タブが表示されたとき `locked_page_view`(page)を記録する。
/// - ボタン押下で `alt_app_launch`(target)を記録し、代替アプリを開く。
class LockedPageBody extends ConsumerWidget {
  const LockedPageBody({
    super.key,
    required this.tab,
    required this.page,
    required this.target,
    required this.icon,
    required this.title,
    required this.description,
    required this.buttonLabel,
    required this.webUri,
    this.onPressed,
  });

  /// このページが載っているタブ(表示された瞬間の検知に使う)。
  final MainTab tab;

  /// `locked_page_view` の `page`(`group` / `localens`)。
  final String page;

  /// `alt_app_launch` の `target`(`line` / `instagram`)。
  final String target;
  final IconData icon;
  final String title;
  final String description;
  final String buttonLabel;
  final Uri webUri;

  /// 指定するとボタンはこれを呼ぶ([webUri] を直接開かず、記録も呼び出し側が行う)。
  /// LocaLens は投稿文を用意する画面を挟むため使う。
  final void Function(BuildContext context)? onPressed;

  Future<void> _launch(BuildContext context, WidgetRef ref) async {
    if (onPressed case final custom?) {
      custom(context);
      return;
    }
    ref.read(analyticsProvider).log(AnalyticsEvents.altAppLaunch, {
      AnalyticsKeys.target: target,
    });
    final messenger = ScaffoldMessenger.of(context);
    final opened = await launchAltApp(webUri: webUri);
    if (!opened) {
      messenger.showSnackBar(const SnackBar(content: Text('アプリを開けませんでした')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return TabShownListener(
      tab: tab,
      onShown: () => ref.read(analyticsProvider).log(
        AnalyticsEvents.lockedPageView,
        {AnalyticsKeys.page: page},
      ),
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 48, color: scheme.primary),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    description,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 32),
                  FilledButton.icon(
                    onPressed: () => _launch(context, ref),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(buttonLabel),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
