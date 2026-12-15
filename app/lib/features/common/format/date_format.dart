import 'package:intl/intl.dart';

/// 値がないときの表示。欠けた項目は不確かな値を断言せずこれを出す。
const String kNoValue = '—';

const String _locale = 'ja_JP';

/// API の日時は UTC。表示は端末のローカル時刻に直す。
DateTime? _local(DateTime? value) => value?.toLocal();

/// `11/3`(日付バッジ用)。
String formatMonthDay(DateTime? value) {
  final d = _local(value);
  return d == null ? kNoValue : DateFormat('M/d', _locale).format(d);
}

/// `11/3 9:05`(メッセージの日時向け)。
String formatMonthDayTime(DateTime? value) {
  final d = _local(value);
  return d == null ? kNoValue : DateFormat('M/d H:mm', _locale).format(d);
}

/// `2026年11月3日(月)`。
String formatDateJa(DateTime? value) {
  final d = _local(value);
  return d == null ? kNoValue : DateFormat('y年M月d日(E)', _locale).format(d);
}

/// `9:00`。
String formatTimeJa(DateTime? value) {
  final d = _local(value);
  return d == null ? kNoValue : DateFormat('H:mm', _locale).format(d);
}

/// `2026年11月3日(月) 9:00`。
String formatDateTimeJa(DateTime? value) {
  final d = _local(value);
  if (d == null) return kNoValue;
  return '${formatDateJa(d)} ${formatTimeJa(d)}';
}

/// 開催期間: 同日なら `日付 9:00〜17:00`、複数日なら `開始〜終了`。どちらも無ければ `—`。
/// [startHasTime] / [endHasTime] が false の側は時刻を出さず日付だけにする(時刻不明を 0:00 と見せないため)。
String formatEventPeriod(
  DateTime? start,
  DateTime? end, {
  bool startHasTime = true,
  bool endHasTime = true,
}) {
  final s = _local(start);
  final e = _local(end);
  String one(DateTime d, bool withTime) =>
      withTime ? formatDateTimeJa(d) : formatDateJa(d);
  if (s == null && e == null) return kNoValue;
  if (s == null) return '〜 ${one(e!, endHasTime)}';
  if (e == null) return one(s, startHasTime);
  final sameDay = s.year == e.year && s.month == e.month && s.day == e.day;
  if (sameDay) {
    if (!startHasTime && !endHasTime) return formatDateJa(s);
    if (startHasTime && endHasTime) {
      return '${formatDateJa(s)} ${formatTimeJa(s)}〜${formatTimeJa(e)}';
    }
    return one(s, startHasTime);
  }
  return '${one(s, startHasTime)}〜${one(e, endHasTime)}';
}

/// `2026年11月`(カレンダー見出し向け)。
String formatYearMonthJa(DateTime value) =>
    DateFormat('y年M月', _locale).format(value);
