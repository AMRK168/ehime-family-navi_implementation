import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics_events.dart';
import '../../../core/analytics/analytics_service.dart';
import '../../../core/api/api_error.dart';
import '../../../core/storage/prefs_providers.dart';
import '../../../models/event.dart';
import '../../../models/event_submission.dart';
import '../../../repositories/repository_providers.dart';
import '../lister_guard.dart';
import '../submission_providers.dart';
import '../submit_validators.dart';
import 'datetime_form_field.dart';

/// 掲載イベントの編集シート(タイトル・日時・場所・説明)。変更した項目だけ送る。
class ListingEditSheet extends ConsumerStatefulWidget {
  const ListingEditSheet({super.key, required this.event});

  final Event event;

  static Future<void> show(BuildContext context, Event event) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ListingEditSheet(event: event),
    );
  }

  @override
  ConsumerState<ListingEditSheet> createState() => _ListingEditSheetState();
}

class _ListingEditSheetState extends ConsumerState<ListingEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title = TextEditingController(
    text: widget.event.title,
  );
  late final TextEditingController _location = TextEditingController(
    text: widget.event.locationName ?? '',
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.event.description ?? '',
  );
  late final DateTime? _originalStart = widget.event.startDate?.toLocal();
  late final DateTime? _originalEnd = widget.event.endDate?.toLocal();
  late DateTime? _start = _originalStart;
  late DateTime? _end = _originalEnd;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _description.dispose();
    super.dispose();
  }

  /// 変更のあった項目だけを入れた差分。
  ListingPatch _patch() {
    final event = widget.event;
    final title = _title.text.trim();
    final location = _location.text.trim();
    final description = _description.text.trim();
    return ListingPatch(
      title: title != event.title ? title : null,
      startDate: _start != _originalStart ? _start : null,
      endDate: _end != _originalEnd ? _end : null,
      locationName: location != (event.locationName ?? '') ? location : null,
      description: description != (event.description ?? '')
          ? description
          : null,
    );
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    final patch = _patch();
    if (patch.toJson().isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    final code = ref.read(listerCodeProvider);
    if (code == null) return;
    // await をまたいで使うものは先に取り出す(シートが閉じられても完了できるように)。
    final container = ProviderScope.containerOf(context);
    final repository = ref.read(listerRepositoryProvider);
    final codeNotifier = ref.read(listerCodeProvider.notifier);
    final analytics = ref.read(analyticsProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final eventId = widget.event.eventId;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await repository.updateListing(code, eventId, patch);
      container.invalidate(myListingsProvider);
      analytics.log(AnalyticsEvents.listingEdited, {
        AnalyticsKeys.eventId: eventId,
      });
      messenger.showSnackBar(const SnackBar(content: Text('掲載内容を更新しました')));
      if (mounted) navigator.pop();
    } on ApiException catch (e) {
      if (isListerForbidden(e)) {
        if (mounted) navigator.pop();
        await revokeListerCode(codeNotifier, messenger);
        return;
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 1);
    final lastDate = DateTime(now.year + 3, 12, 31);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _formKey,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('掲載内容を編集', style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextFormField(
              controller: _title,
              enabled: !_saving,
              maxLength: 100,
              decoration: const InputDecoration(labelText: 'イベント名'),
              validator: (v) => validateRequired(v, 'イベント名'),
            ),
            const SizedBox(height: 8),
            DateTimeFormField(
              label: '開始日時',
              value: _start,
              firstDate: firstDate,
              lastDate: lastDate,
              onChanged: (v) => setState(() => _start = v),
            ),
            const SizedBox(height: 16),
            DateTimeFormField(
              label: '終了日時',
              value: _end,
              firstDate: firstDate,
              lastDate: lastDate,
              onChanged: (v) => setState(() => _end = v),
              validator: (v) {
                final start = _start;
                if (v != null && start != null && v.isBefore(start)) {
                  return '終了日時は開始日時より後にしてください';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _location,
              enabled: !_saving,
              maxLength: 100,
              decoration: const InputDecoration(labelText: '場所'),
              validator: (v) => validateRequired(v, '場所'),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _description,
              enabled: !_saving,
              maxLength: 500,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(labelText: '説明'),
              validator: (v) => validateRequired(v, '説明'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: theme.colorScheme.onPrimary,
                      ),
                    )
                  : const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }
}
