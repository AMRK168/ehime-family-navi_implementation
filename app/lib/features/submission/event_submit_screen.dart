import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/main_navigation_providers.dart';
import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../models/event.dart';
import '../common/widgets/tab_shown_listener.dart';
import 'submission_providers.dart';
import 'widgets/submission_history_section.dart';
import 'widgets/submit_done_view.dart';
import 'widgets/submit_form.dart';

/// 掲載期間の注意(business_listing_spec_v2.md 7章)。
const String kListingPeriodNotice = '掲載は承認から3か月までです。続ける場合は再申請してください';

/// S-09 イベント掲載(タブ画面。AppBar なし)。
/// 申請には運営の確認が必要。電話番号は画面のメモリ上にだけ置く。
class EventSubmitScreen extends ConsumerStatefulWidget {
  const EventSubmitScreen({super.key});

  @override
  ConsumerState<EventSubmitScreen> createState() => _EventSubmitScreenState();
}

class _EventSubmitScreenState extends ConsumerState<EventSubmitScreen> {
  /// 今のフォームで `submission_started` を記録済みか。
  bool _startLogged = false;

  /// フォームを開いたとき、フォーム1つにつき1回だけ記録する。
  void _logStarted() {
    if (_startLogged) return;
    _startLogged = true;
    ref.read(analyticsProvider).log(AnalyticsEvents.submissionStarted);
  }

  void _reset() {
    ref.read(submitControllerProvider.notifier).reset();
    // 新しいフォームを開いたので、あらためて1回記録する。
    _startLogged = false;
    _logStarted();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phase = ref.watch(submitControllerProvider.select((s) => s.phase));
    // 完了画面のまま掲載管理から「再申請」が来たら、フォームを開き直してコピーを見せる。
    ref.listen<Event?>(resubmitSourceProvider, (previous, next) {
      if (next != null &&
          ref.read(submitControllerProvider).phase == SubmitPhase.done) {
        _reset();
      }
    });
    return TabShownListener(
      tab: MainTab.submit,
      onShown: () {
        if (phase != SubmitPhase.done) _logStarted();
      },
      child: Scaffold(
        body: SafeArea(
          child: phase == SubmitPhase.done
              ? SubmitDoneView(onReset: _reset)
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text('イベント掲載', style: theme.textTheme.headlineSmall),
                    const SizedBox(height: 8),
                    const SubmissionHistorySection(),
                    Text(
                      'イベント掲載には運営の確認が必要です。申請後、運営からご連絡のうえ掲載します',
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      kListingPeriodNotice,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const SubmitForm(),
                  ],
                ),
        ),
      ),
    );
  }
}
