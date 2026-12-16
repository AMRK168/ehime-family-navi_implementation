import 'package:flutter/material.dart';

import '../../common/widgets/choice_buttons.dart';

import '../../../models/listing_request.dart';
import '../submit_validators.dart';
import 'date_form_field.dart';
import 'price_band_field.dart';

/// 変更の申請の入力値(すべて任意。入れたものだけ送る)。テキストのコントローラーはこのクラスが持つ。
class ChangeRequestDraft {
  final title = TextEditingController();
  final location = TextEditingController();
  final description = TextEditingController();
  final hoursNote = TextEditingController();
  final website = TextEditingController();
  String? priceBand;

  /// ホームページの掲載をやめる(true なら [website] の入力は使わない)。
  bool clearWebsite = false;

  /// 事前の予約(null は変えない)。
  bool? reservationRequired;
  DateTime? startDate;
  DateTime? endDate;

  static String? _filled(TextEditingController c) {
    final text = c.text.trim();
    return text.isEmpty ? null : text;
  }

  ListingChanges toChanges() => ListingChanges(
    title: _filled(title),
    locationName: _filled(location),
    description: _filled(description),
    priceBand: priceBand,
    hoursNote: _filled(hoursNote),
    reservationRequired: reservationRequired,
    websiteUrl: clearWebsite ? null : _filled(website),
    clearWebsite: clearWebsite,
    startDate: startDate,
    endDate: endDate,
  );

  void dispose() {
    title.dispose();
    location.dispose();
    description.dispose();
    hoursNote.dispose();
    website.dispose();
  }
}

/// 変更の申請の項目(イベント名・場所・説明・ホームページ・料金・時間の補足・事前の予約・開始日・終了日)。
class ChangeRequestFields extends StatelessWidget {
  const ChangeRequestFields({
    super.key,
    required this.draft,
    required this.onChanged,
    this.enabled = true,
  });

  final ChangeRequestDraft draft;

  static const String _keep = 'keep';
  static const String _required = 'required';
  static const String _notRequired = 'notRequired';

  /// 料金・事前の予約・日付・ホームページの掲載をやめるを変えたとき(親が setState する)。
  final VoidCallback onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final lastDate = DateTime(today.year + 3, 12, 31);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '変えたい項目だけ入力してください(空欄の項目は今のままです)',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: draft.title,
          enabled: enabled,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'イベント名'),
        ),
        TextFormField(
          controller: draft.location,
          enabled: enabled,
          maxLength: 100,
          decoration: const InputDecoration(labelText: '場所'),
        ),
        TextFormField(
          controller: draft.description,
          enabled: enabled,
          maxLength: 500,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(labelText: '説明'),
        ),
        TextFormField(
          controller: draft.website,
          enabled: enabled && !draft.clearWebsite,
          keyboardType: TextInputType.url,
          autocorrect: false,
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'ホームページのURL'),
          validator: (v) => draft.clearWebsite ? null : validateWebsiteUrl(v),
        ),
        CheckboxListTile(
          value: draft.clearWebsite,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('ホームページの掲載をやめる'),
          onChanged: enabled
              ? (v) {
                  draft.clearWebsite = v ?? false;
                  onChanged();
                }
              : null,
        ),
        PriceBandField(
          value: draft.priceBand,
          enabled: enabled,
          label: '料金',
          helperText: '変えるときだけ選んでください(もう一度押すと外せます)',
          onChanged: (v) {
            draft.priceBand = v;
            onChanged();
          },
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: draft.hoursNote,
          enabled: enabled,
          maxLength: 60,
          decoration: const InputDecoration(labelText: '時間の補足'),
        ),
        Text('事前の予約', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ChoiceButtons<String>(
          options: const [
            (_keep, '変えない'),
            (_required, '必要'),
            (_notRequired, '不要'),
          ],
          isSelected: (v) =>
              v ==
              switch (draft.reservationRequired) {
                true => _required,
                false => _notRequired,
                null => _keep,
              },
          onPressed: enabled
              ? (v) {
                  draft.reservationRequired = switch (v) {
                    _required => true,
                    _notRequired => false,
                    _ => null,
                  };
                  onChanged();
                }
              : null,
        ),
        const SizedBox(height: 16),
        DateFormField(
          label: '開始日',
          value: draft.startDate,
          enabled: enabled,
          clearable: true,
          firstDate: today,
          lastDate: lastDate,
          onChanged: (v) {
            draft.startDate = v;
            onChanged();
          },
        ),
        const SizedBox(height: 16),
        DateFormField(
          label: '終了日',
          value: draft.endDate,
          enabled: enabled,
          clearable: true,
          firstDate: draft.startDate ?? today,
          lastDate: lastDate,
          onChanged: (v) {
            draft.endDate = v;
            onChanged();
          },
          validator: (v) => validateDateOrder(draft.startDate, v),
        ),
      ],
    );
  }
}
