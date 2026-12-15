import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../models/thread.dart';
import '../common/widgets/async_value_view.dart';
import 'thread_messages_notifier.dart';
import 'thread_providers.dart';
import 'widgets/message_bubble.dart';
import 'widgets/thread_input_bar.dart';
import 'widgets/thread_status_chip.dart';

/// 運営とのやりとり(申請1件ごとのスレッド。operator_console_spec_v2.md 2.3)。
///
/// - 開いている間は10分ごとに取り直す。画面を引けばすぐ取り直す(リアルタイムにはしない)。
/// - 取り直すたびに、このスレッドの「最後に見た日時」を最新のメッセージの日時にし、
///   一覧(`threadsProvider`)を取り直して未読の印を更新する。
class ThreadScreen extends ConsumerStatefulWidget {
  const ThreadScreen({super.key, required this.threadId, required this.title});

  final String threadId;

  /// 一覧にまだ無いとき(送った直後など)の見出し。
  final String title;

  static const Duration refreshInterval = Duration(minutes: 10);

  @override
  ConsumerState<ThreadScreen> createState() => _ThreadScreenState();
}

class _ThreadScreenState extends ConsumerState<ThreadScreen> {
  final _scroll = ScrollController();
  final _input = TextEditingController();
  Timer? _timer;
  bool _sending = false;
  int _shownCount = -1;

  ThreadMessagesNotifier get _notifier =>
      ref.read(threadMessagesProvider(widget.threadId).notifier);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      ThreadScreen.refreshInterval,
      (_) => unawaited(_notifier.refresh()),
    );
    ref.listenManual<AsyncValue<List<ThreadMessage>>>(
      threadMessagesProvider(widget.threadId),
      (previous, next) {
        // build 中にほかの Provider を変えないよう、処理は後回しにする。
        if (next case AsyncData(:final value)) {
          Future.microtask(() {
            if (mounted) _onMessages(value);
          });
        }
      },
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  /// 取得・送信のたび: 既読にして未読の印を更新し、件数が変わったら一番下へ送る。
  void _onMessages(List<ThreadMessage> messages) {
    DateTime? newest;
    for (final m in messages) {
      final at = m.createdAt;
      if (at != null && (newest == null || at.isAfter(newest))) newest = at;
    }
    if (newest != null) {
      unawaited(
        ref
            .read(threadLastSeenProvider.notifier)
            .markSeen(widget.threadId, newest),
      );
    }
    ref.invalidate(threadsProvider);
    if (messages.length != _shownCount) {
      _shownCount = messages.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    }
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    if (_sending || body.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _sending = true);
    try {
      await _notifier.send(body);
      _input.clear();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = ref.watch(threadSummaryProvider(widget.threadId));
    final messages = ref.watch(threadMessagesProvider(widget.threadId));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          summary?.title ?? widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (summary != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Text('申請の状態', style: theme.textTheme.bodyMedium),
                    const SizedBox(width: 8),
                    ThreadStatusChip(status: summary.submissionStatus),
                  ],
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _notifier.refresh,
                child: AsyncValueView<List<ThreadMessage>>(
                  value: messages,
                  onRetry: () => unawaited(_notifier.refresh()),
                  emptyMessage: 'まだメッセージはありません',
                  emptyIcon: Icons.forum_outlined,
                  data: (items) => ListView.builder(
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: items.length,
                    itemBuilder: (context, i) =>
                        MessageBubble(message: items[i]),
                  ),
                ),
              ),
            ),
            ThreadInputBar(
              controller: _input,
              sending: _sending,
              onSend: _send,
            ),
          ],
        ),
      ),
    );
  }
}
