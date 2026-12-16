// 掲載申請フォームの入力検証(画面から切り離した純粋関数)。

import '../../models/event_schedule.dart';
import '../event_detail/widgets/external_launcher.dart';

/// 必須の文字列。空白だけも不可。
String? validateRequired(String? value, String label) =>
    (value ?? '').trim().isEmpty ? '$labelを入力してください' : null;

final RegExp _phonePattern = RegExp(r'^\+?[0-9()\- ]{8,30}$');

/// 連絡先電話番号の簡易検証。サーバー(`submissions.ts`)と同じく、
/// 数字・`-`・`()`・空白(先頭の `+` のみ可)で、数字が10〜13桁であること。
String? validatePhone(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return '連絡先の電話番号を入力してください';
  final digits = text.replaceAll(RegExp(r'\D'), '').length;
  if (!_phonePattern.hasMatch(text) || digits < 10 || digits > 13) {
    return '電話番号の形式を確認してください(例: 089-123-4567)';
  }
  return null;
}

/// ホームページの URL(任意)。空なら OK。サーバー(`eventFields.ts` の websiteField)と同じく、
/// http/https でホスト名のある URL だけ(ユーザー名・パスワードつきは不可)。
String? validateWebsiteUrl(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return null;
  final uri = ExternalLauncher.parseHttpUrl(text);
  if (uri == null || uri.userInfo.isNotEmpty) {
    return 'http:// か https:// で始まるURLを入力してください';
  }
  return null;
}

/// 1日の時間帯の上限(backend/src/core/schedule.ts の MAX_SLOTS_PER_DAY)。
const int kMaxSlotsPerDay = 2;

/// 時間帯の検証(サーバーと同じ規則): 2つまで、終了は開始より後、時間帯どうしが重ならない。
String? validateSlots(List<TimeSlot> slots) {
  if (slots.length > kMaxSlotsPerDay) {
    return '時間帯は1日$kMaxSlotsPerDayつまでです';
  }
  for (final s in slots) {
    if (s.closeMinutes <= s.openMinutes) return '終了時刻は開始時刻より後にしてください';
  }
  final sorted = [...slots]
    ..sort((a, b) => a.openMinutes.compareTo(b.openMinutes));
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i].openMinutes < sorted[i - 1].closeMinutes) {
      return '時間帯が重なっています';
    }
  }
  return null;
}

/// 終了日が開始日より前でないか(どちらかが空なら検証しない)。
String? validateDateOrder(DateTime? start, DateTime? end) {
  if (start == null || end == null) return null;
  return end.isBefore(start) ? '終了日は開始日以降にしてください' : null;
}
