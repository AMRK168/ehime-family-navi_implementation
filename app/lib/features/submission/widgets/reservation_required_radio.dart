import 'bool_radio_field.dart';

/// 事前の予約が必要かのラジオ(必須選択)。`true` = 必要 / `false` = 不要。
/// 詳細画面の「予約」の行に出る(参加の前に主催者へ申し込むか)。
class ReservationRequiredRadio extends BoolRadioField {
  ReservationRequiredRadio({
    super.key,
    required super.value,
    required super.onChanged,
  }) : super(
         title: '事前の予約(必須)',
         trueTitle: '必要(参加の前に主催者へ申し込む)',
         falseTitle: '不要(当日そのまま参加できる)',
         requiredMessage: '事前の予約が必要かどうかを選んでください',
       );
}
