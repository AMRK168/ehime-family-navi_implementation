import 'package:flutter/material.dart';

/// 値を親が持つ FormField の土台。親の値が変わったとき(前回の内容のコピー・期間の変更でお休みの日が外れたなど)、
/// 表示もその値に合わせる(素の FormField は initialValue を最初の1回しか見ない)。
///
/// 使う側は `field.didChange(v)` のあと親の onChanged へ同じ値を渡すこと(値が一致していれば何もしない)。
class ControlledFormField<T> extends FormField<T> {
  const ControlledFormField({
    super.key,
    required T value,
    required super.builder,
    super.validator,
    super.enabled,
  }) : super(initialValue: value);

  @override
  FormFieldState<T> createState() => _ControlledFormFieldState<T>();
}

class _ControlledFormFieldState<T> extends FormFieldState<T> {
  @override
  void didUpdateWidget(covariant FormField<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != value) setValue(widget.initialValue);
  }
}
