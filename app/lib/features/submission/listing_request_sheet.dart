import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../core/api/api_error.dart';
import '../../models/event.dart';
import '../../models/listing_request.dart';
import '../../repositories/repository_providers.dart';
import 'listings_providers.dart';
import 'widgets/change_request_fields.dart';

/// 運営への連絡シート(「変更の申請」か「相談」)。
/// 送ったらシートを閉じ、このイベントの運営とのやりとり(スレッド画面)に進む。
/// 送った連絡と運営からの返事は、スレッドに並ぶ。
class ListingRequestSheet extends ConsumerStatefulWidget {
  const ListingRequestSheet({super.key, required this.event});

  final Event event;

  /// 送ったときの案内。
  static const String sentMessage = '運営に送りました。運営からの返事は『運営とのやりとり』に届きます';

  /// シートを開く。送ったら(応答に `threadId` があれば)スレッド画面を開く。
  static Future<void> show(BuildContext context, Event event) async {
    final sent = await showModalBottomSheet<ListingRequest>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ListingRequestSheet(event: event),
    );
    if (sent == null || !context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text(sentMessage)));
    final threadId = sent.threadId;
    if (threadId == null) return;
    await AppRouter.openThread(context, threadId: threadId, title: event.title);
  }

  @override
  ConsumerState<ListingRequestSheet> createState() =>
      _ListingRequestSheetState();
}

class _ListingRequestSheetState extends ConsumerState<ListingRequestSheet> {
  final _formKey = GlobalKey<FormState>();
  final _changes = ChangeRequestDraft();
  final _message = TextEditingController();
  String _type = ListingRequestType.change;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _changes.dispose();
    _message.dispose();
    super.dispose();
  }

  /// 入力から送る内容を作る。足りなければ理由を [_error] に入れて null。
  ListingRequestDraft? _draft() {
    final message = _message.text.trim();
    if (_type == ListingRequestType.consult) {
      if (message.isEmpty) {
        setState(() => _error = '相談の内容を入力してください');
        return null;
      }
      return ListingRequestDraft.consult(message);
    }
    final changes = _changes.toChanges();
    if (changes.isEmpty) {
      setState(() => _error = '変更する項目を1つ以上入力してください');
      return null;
    }
    return ListingRequestDraft.change(changes, message: message);
  }

  Future<void> _send() async {
    if (_sending || !(_formKey.currentState?.validate() ?? false)) return;
    final draft = _draft();
    if (draft == null) return;
    final container = ProviderScope.containerOf(context);
    final repository = ref.read(businessRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final sent = await repository.createRequest(widget.event.eventId, draft);
      // 案内とスレッド画面への移動は、閉じたあと [ListingRequestSheet.show] が行う。
      if (mounted) navigator.pop(sent);
    } on ApiException catch (e) {
      if (isNotBusiness(e)) {
        if (mounted) navigator.pop();
        revokeBusiness(container, messenger);
        return;
      }
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final consult = _type == ListingRequestType.consult;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('運営への連絡', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              widget.event.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: ListingRequestType.change,
                  label: Text('変更の申請'),
                ),
                ButtonSegment(
                  value: ListingRequestType.consult,
                  label: Text('相談'),
                ),
              ],
              selected: {_type},
              onSelectionChanged: _sending
                  ? null
                  : (s) => setState(() {
                      _type = s.first;
                      _error = null;
                    }),
            ),
            const SizedBox(height: 12),
            if (!consult)
              ChangeRequestFields(
                draft: _changes,
                enabled: !_sending,
                onChanged: () => setState(() => _error = null),
              ),
            TextFormField(
              controller: _message,
              enabled: !_sending,
              maxLength: 1000,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: consult ? '相談の内容' : 'ひとこと(任意)',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            FilledButton(
              onPressed: _sending ? null : _send,
              child: _sending
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: theme.colorScheme.onPrimary,
                      ),
                    )
                  : const Text('送る'),
            ),
          ],
        ),
      ),
    );
  }
}
