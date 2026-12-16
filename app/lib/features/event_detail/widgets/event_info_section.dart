import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/maps/maps_links.dart';
import '../../../models/event.dart';
import '../../../models/price_band.dart';
import '../../common/format/category_labels.dart';
import '../../common/format/date_format.dart';
import '../../common/format/recurrence_format.dart';
import '../../common/format/schedule_format.dart';
import '../organizer_contact.dart';
import 'external_launcher.dart';
import 'info_row.dart';

/// 日程・時間・お休み・料金・電話・ホームページ・場所・カテゴリ・説明の一覧。欠けた項目(`missingFields` か値なし)は「—」。
/// 不確かな値を断言しないため、`missingFields` に挙がっている項目は値があっても出さない。
/// 電話・ホームページの行を押すと `organizer_contact` を記録する([OrganizerContact])。
class EventInfoSection extends ConsumerWidget {
  const EventInfoSection({super.key, required this.event, required this.via});

  final Event event;

  /// 詳細画面を開いた経由(AnalyticsVia)。
  final String via;

  bool _missing(String field) => event.missingFields.contains(field);

  String _text(String? value, String field) {
    if (_missing(field) || value == null || value.trim().isEmpty) {
      return kNoValue;
    }
    return value;
  }

  /// 時刻が分からないときに日程の下へ出す案内。
  static const String unknownTimeNote = '開始・終了の時刻は不明です。主催者へご確認ください';

  /// 料金の行の注意(business_listing_spec_v2.md 2.2)。
  static const String priceNote = '料金は目安です。参加の前に、主催者へ予約・確認の連絡をしてください';

  /// 料金不明(AI収集など)のときの料金の行。
  static const String unknownPriceText = '料金は主催者にご確認ください';

  bool get _hasStart => !_missing('startDate') && event.startDate != null;
  bool get _hasEnd => !_missing('endDate') && event.endDate != null;

  /// 開催期間。申請のイベントは日付だけで届くので、日付だけの表示になる。
  String _period() => formatEventPeriod(
    _hasStart ? event.startDate : null,
    _hasEnd ? event.endDate : null,
    startHasTime: event.startHasTime,
    endHasTime: event.endHasTime,
  );

  /// 時間が未定(unknown)で、日付に時刻も無い(AI収集など)ときだけ案内を出す。日付も無ければ「—」だけにする。
  String? _periodNote() {
    if (!event.hours.isUnknown) return null;
    if (!_hasStart && !_hasEnd) return null;
    final startUnknown = _hasStart && !event.startHasTime;
    final endUnknown = _hasEnd && !event.endHasTime;
    return startUnknown || endUnknown ? unknownTimeNote : null;
  }

  Future<void> _openRoute(BuildContext context, Uri route) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await ExternalLauncher.openUrl(route.toString())) {
      messenger.showSnackBar(const SnackBar(content: Text('地図を開けませんでした')));
    }
  }

  /// 日程の行。毎週・隔週などの決まりがある掲載は、決まりと次回の開催日を出す。
  InfoRow _scheduleRow() {
    final period = _period();
    final periodNote = _periodNote();
    final recurring = recurringScheduleText(
      event,
      DateTime.now(),
      period: period,
    );
    if (recurring == null) {
      return InfoRow(
        icon: Icons.event_outlined,
        label: '日程',
        value: period,
        note: periodNote,
      );
    }
    final notes = [?recurring.note, ?periodNote];
    return InfoRow(
      icon: Icons.event_outlined,
      label: '日程',
      value: recurring.value,
      note: notes.isEmpty ? null : notes.join('\n'),
      noteIsWarning: recurring.noUpcoming || periodNote != null,
    );
  }

  /// 予約の行。予約の要否が分からない(AI収集など)ときは出さない。
  InfoRow? _reservationRow() => switch (event.reservationRequired) {
    true => const InfoRow(
      icon: Icons.how_to_reg_outlined,
      label: '予約',
      value: reservationRequiredText,
      note: reservationRequiredNote,
    ),
    false => const InfoRow(
      icon: Icons.how_to_reg_outlined,
      label: '予約',
      value: reservationNotRequiredText,
    ),
    null => null,
  };

  static const String reservationRequiredText = '事前の予約が必要です';
  static const String reservationRequiredNote = '参加の前に主催者へ申し込んでください';
  static const String reservationNotRequiredText = '予約は不要です';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category = event.category;
    final phone = event.contactPhone;
    final website = event.websiteUrl;
    final websiteLabel = ExternalLauncher.shortLabelOf(website);
    final hours = hoursText(event.hours);
    final note = event.hoursNote?.trim();
    final closed = closedText(event);
    final priceKnown = event.priceBand != PriceBand.unknown;
    final reservation = _reservationRow();
    // 不確かな場所名(missingFields)は目的地に使わない。座標があればそれで開く。
    final route = directionsUri(
      event,
      locationName: _missing('locationName') ? null : event.locationName,
    );
    return Column(
      children: [
        _scheduleRow(),
        if (hours != null)
          InfoRow(
            icon: Icons.schedule_outlined,
            label: '時間',
            value: hours,
            note: note == null || note.isEmpty ? null : note,
            noteIsWarning: false,
          ),
        if (closed != null)
          InfoRow(
            icon: Icons.event_busy_outlined,
            label: 'お休み',
            value: closed,
          ),
        InfoRow(
          icon: Icons.payments_outlined,
          label: '料金',
          value: priceKnown
              ? PriceBand.labelOf(event.priceBand)
              : unknownPriceText,
          note: priceKnown ? priceNote : null,
        ),
        ?reservation,
        if (phone != null && phone.isNotEmpty)
          InfoRow(
            icon: Icons.phone_outlined,
            label: '電話',
            value: phone,
            onTap: () => OrganizerContact.call(
              context,
              ref,
              eventId: event.eventId,
              phone: phone,
              via: via,
            ),
          ),
        if (website != null && websiteLabel != null)
          InfoRow(
            icon: Icons.language,
            label: 'ホームページ',
            value: websiteLabel,
            onTap: () => OrganizerContact.openWebsite(
              context,
              ref,
              eventId: event.eventId,
              url: website,
              via: via,
            ),
          ),
        InfoRow(
          icon: Icons.place_outlined,
          label: '場所',
          value: _text(event.locationName, 'locationName'),
          action: route == null
              ? null
              : OutlinedButton.icon(
                  onPressed: () => _openRoute(context, route),
                  icon: const Icon(Icons.directions_outlined, size: 18),
                  label: const Text('地図でルートを見る'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
        ),
        InfoRow(
          icon: Icons.category_outlined,
          label: 'カテゴリ',
          value: category == null || category.isEmpty
              ? kNoValue
              : categoryLabelOf(category),
        ),
        InfoRow(
          icon: Icons.notes_outlined,
          label: '説明',
          value: _text(event.description, 'description'),
        ),
      ],
    );
  }
}
