import 'bool_radio_field.dart';

/// 電話番号の掲載可否ラジオ(必須選択。未選択のままでは送信できない)。
/// `true` = 掲載してよい / `false` = 掲載しない(運営連絡用のみ)。
class PhonePublishRadio extends BoolRadioField {
  PhonePublishRadio({super.key, required super.value, required super.onChanged})
    : super(
        title: '電話番号の掲載(必須)',
        trueTitle: '掲載してよい',
        trueSubtitle: '承認後、掲載情報に電話番号を公開します',
        falseTitle: '掲載しない(運営連絡用のみ)',
        falseSubtitle: '運営の確認にだけ使い、公開しません',
        requiredMessage: '掲載の可否を選んでください',
      );
}
