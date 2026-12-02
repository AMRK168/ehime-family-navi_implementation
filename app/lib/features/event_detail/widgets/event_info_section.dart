import 'package:flutter/material.dart';

import '../../../core/maps/maps_links.dart';
import '../../../models/event.dart';
import '../../common/format/date_format.dart';
import '../../common/format/category_labels.dart';
import 'external_launcher.dart';
import 'info_row.dart';

/// 日時・場所・カテゴリ・説明・電話の一覧。欠けた項目(`missingFields` か値なし)は「—」。
/// 不確かな値を断言しないため、`missingFields` に挙がっている項目は値があっても出さない。
class EventInfoSection extends StatelessWidget {
  const EventInfoSection({super.key, required this.event});

  final Event event;

  bool _missing(String field) => event.missingFields.contains(field);

  String _text(String? value, String field) {
    if (_missing(field) || value == null || value.trim().isEmpty) {
      return kNoValue;
    }
    return value;
  }

  /// 時刻が分からないときに日時の下へ出す案内。
  static const String unknownTimeNote = '開始・終了の時刻は不明です。主催者へご確認ください';

  bool get _hasStart => !_missing('startDate') && event.startDate != null;
  bool get _hasEnd => !_missing('endDate') && event.endDate != null;

  String _period() => formatEventPeriod(
    _hasStart ? event.startDate : null,
    _hasEnd ? event.endDate : null,
    startHasTime: event.startHasTime,
    endHasTime: event.endHasTime,
  );

  /// 日付はあるが時刻が無い(AI収集など)ときだけ案内を出す。日付も無ければ「—」だけにする。
  String? _periodNote() {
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

  Future<void> _call(BuildContext context, String phone) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await ExternalLauncher.dial(phone)) {
      messenger.showSnackBar(const SnackBar(content: Text('電話アプリを開けませんでした')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final category = event.category;
    final phone = event.contactPhone;
    // 不確かな場所名(missingFields)は目的地に使わない。座標があればそれで開く。
    final route = directionsUri(
      event,
      locationName: _missing('locationName') ? null : event.locationName,
    );
    return Column(
      children: [
        InfoRow(
          icon: Icons.event_outlined,
          label: '日時',
          value: _period(),
          note: _periodNote(),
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
        if (phone != null && phone.isNotEmpty)
          InfoRow(
            icon: Icons.phone_outlined,
            label: '電話',
            value: phone,
            onTap: () => _call(context, phone),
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
