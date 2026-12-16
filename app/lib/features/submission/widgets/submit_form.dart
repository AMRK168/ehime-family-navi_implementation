import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/event.dart';
import '../../../models/event_submission.dart';
import '../../../models/price_band.dart';
import '../hours_draft.dart';
import '../picked_image.dart';
import '../recurrence_draft.dart';
import '../submission_providers.dart';
import '../submit_validators.dart';
import 'image_picker_field.dart';
import 'phone_publish_radio.dart';
import 'price_band_field.dart';
import 'reservation_required_radio.dart';
import 'resubmit_banner.dart';
import 'schedule_section.dart';

/// S-09 の申請フォーム。入力値(電話番号を含む)はこの State のメモリ上だけに持ち、
/// ログ・SharedPreferences・Provider の状態には残さない。申請成功でフォームごと破棄される。
///
/// 掲載管理の「再申請」で [resubmitSourceProvider] に元のイベントが入ると、内容をコピーする(日付は空のまま)。
class SubmitForm extends ConsumerStatefulWidget {
  const SubmitForm({super.key});

  @override
  ConsumerState<SubmitForm> createState() => _SubmitFormState();
}

class _SubmitFormState extends ConsumerState<SubmitForm> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _location = TextEditingController();
  final _description = TextEditingController();
  final _hoursNote = TextEditingController();
  final _website = TextEditingController();
  final _phone = TextEditingController();
  DateTime? _start;
  DateTime? _end;
  RecurrenceDraft _recurrence = const RecurrenceDraft();
  HoursDraft _hours = const HoursDraft();
  List<DateTime> _closed = const [];
  String? _price;
  bool? _reservationRequired;
  bool? _phonePublishAllowed;
  PickedImage? _image;

  @override
  void initState() {
    super.initState();
    final source = ref.read(resubmitSourceProvider);
    if (source != null) _copyFrom(source);
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _description.dispose();
    _hoursNote.dispose();
    _website.dispose();
    _phone.dispose();
    super.dispose();
  }

  /// 前回の内容(ホームページを含む)をコピーする。開催日・お休みの日は新しく入れてもらう
  /// (開催日の決め方はコピーし、「日付を選ぶ」の日付だけ空にする)。
  void _copyFrom(Event e) {
    _title.text = e.title;
    _location.text = e.locationName ?? '';
    _description.text = e.description ?? '';
    _hoursNote.text = e.hoursNote ?? '';
    _website.text = e.websiteUrl ?? '';
    _price = PriceBand.submittable.contains(e.priceBand) ? e.priceBand : null;
    _reservationRequired = e.reservationRequired;
    _recurrence = RecurrenceDraft.fromRecurrence(
      e.recurrence,
    ).copyWith(dates: const []);
    _hours = HoursDraft.fromHours(e.hours);
    _start = null;
    _end = null;
    _closed = const [];
  }

  Future<void> _submit() async {
    final start = _start;
    final publish = _phonePublishAllowed;
    final price = _price;
    final reservation = _reservationRequired;
    if (!(_formKey.currentState?.validate() ?? false) ||
        start == null ||
        publish == null ||
        price == null ||
        reservation == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('入力内容を確認してください')));
      return;
    }
    FocusScope.of(context).unfocus();
    final draft = EventDraft(
      title: _title.text.trim(),
      startDate: start,
      endDate: _end,
      locationName: _location.text.trim(),
      description: _description.text.trim(),
      priceBand: price,
      reservationRequired: reservation,
      recurrence: _recurrence.toRecurrence(),
      hours: _hours.toHours(),
      closedDates: _closed,
      hoursNote: _hoursNote.text.trim(),
      websiteUrl: _website.text.trim(),
    );
    await ref
        .read(submitControllerProvider.notifier)
        .submit(
          draft: draft,
          phone: _phone.text.trim(),
          phonePublishAllowed: publish,
          image: _image,
          previousEventId: ref.read(resubmitSourceProvider)?.eventId,
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(submitControllerProvider);
    final source = ref.watch(resubmitSourceProvider);
    ref.listen<Event?>(resubmitSourceProvider, (previous, next) {
      if (next != null && next.eventId != previous?.eventId) {
        setState(() => _copyFrom(next));
      }
    });
    final submitting = state.phase == SubmitPhase.submitting;
    final today = DateUtils.dateOnly(DateTime.now());
    final lastDate = DateTime(today.year + 3, 12, 31);
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (source != null) ...[
            ResubmitBanner(
              title: source.title,
              onCancel: () =>
                  ref.read(resubmitSourceProvider.notifier).clear(),
            ),
            const SizedBox(height: 16),
          ],
          TextFormField(
            controller: _title,
            enabled: !submitting,
            maxLength: 100,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'イベント名'),
            validator: (v) => validateRequired(v, 'イベント名'),
          ),
          const SizedBox(height: 8),
          ScheduleSection(
            start: _start,
            end: _end,
            recurrence: _recurrence,
            hours: _hours,
            closedDates: _closed,
            enabled: !submitting,
            firstDate: today,
            lastDate: lastDate,
            onStartChanged: (v) => setState(() => _start = v),
            onEndChanged: (v) => setState(() => _end = v),
            onRecurrenceChanged: (v) => setState(() => _recurrence = v),
            onHoursChanged: (v) => setState(() => _hours = v),
            onClosedDatesChanged: (v) => setState(() => _closed = v),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _hoursNote,
            enabled: !submitting,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: '時間の補足(任意)',
              hintText: '例: 最終受付は15:30',
            ),
          ),
          const SizedBox(height: 8),
          PriceBandField(
            value: _price,
            enabled: !submitting,
            isRequired: true,
            label: '参加費(1人あたり・大人も子どもも同じ目安)',
            onChanged: (v) => setState(() => _price = v),
          ),
          const SizedBox(height: 8),
          ReservationRequiredRadio(
            value: _reservationRequired,
            onChanged: (v) => setState(() => _reservationRequired = v),
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _location,
            enabled: !submitting,
            maxLength: 100,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: '場所'),
            validator: (v) => validateRequired(v, '場所'),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _description,
            enabled: !submitting,
            maxLength: 500,
            minLines: 3,
            maxLines: 5,
            decoration: const InputDecoration(labelText: '説明(短文)'),
            validator: (v) => validateRequired(v, '説明'),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _website,
            enabled: !submitting,
            keyboardType: TextInputType.url,
            autocorrect: false,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'ホームページのURL(任意)',
              helperText: 'お持ちの場合だけ入力してください。空欄のままで申請できます',
              helperMaxLines: 2,
            ),
            validator: validateWebsiteUrl,
          ),
          const SizedBox(height: 8),
          ImagePickerField(
            image: _image,
            enabled: !submitting,
            onChanged: (v) => setState(() => _image = v),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _phone,
            enabled: !submitting,
            keyboardType: TextInputType.phone,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 30,
            decoration: const InputDecoration(
              labelText: '連絡先の電話番号(必須)',
              helperText: '個人の電話ではなく、連絡を受けてよい番号を入力してください',
              helperMaxLines: 2,
            ),
            validator: validatePhone,
          ),
          const SizedBox(height: 8),
          PhonePublishRadio(
            value: _phonePublishAllowed,
            onChanged: (v) => setState(() => _phonePublishAllowed = v),
          ),
          if (state.error != null) ...[
            const SizedBox(height: 8),
            Text(
              state.error!,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: submitting ? null : _submit,
            child: submitting
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: theme.colorScheme.onPrimary,
                    ),
                  )
                : const Text('申請する'),
          ),
        ],
      ),
    );
  }
}
