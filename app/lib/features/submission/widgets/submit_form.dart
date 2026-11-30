import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../code_register_sheet.dart';
import '../picked_image.dart';
import '../submission_providers.dart';
import '../submit_validators.dart';
import 'datetime_form_field.dart';
import 'image_picker_field.dart';
import 'phone_publish_radio.dart';

/// S-09 の申請フォーム。入力値(電話番号を含む)はこの State のメモリ上だけに持ち、
/// ログ・SharedPreferences・Provider の状態には残さない。申請成功でフォームごと破棄される。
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
  final _phone = TextEditingController();
  DateTime? _start;
  DateTime? _end;
  bool? _phonePublishAllowed;
  PickedImage? _image;

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _description.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final start = _start;
    final publish = _phonePublishAllowed;
    if (!(_formKey.currentState?.validate() ?? false) ||
        start == null ||
        publish == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('入力内容を確認してください')));
      return;
    }
    FocusScope.of(context).unfocus();
    await ref
        .read(submitControllerProvider.notifier)
        .submit(
          title: _title.text.trim(),
          startDate: start,
          endDate: _end,
          locationName: _location.text.trim(),
          description: _description.text.trim(),
          phone: _phone.text.trim(),
          phonePublishAllowed: publish,
          image: _image,
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(submitControllerProvider);
    final submitting = state.phase == SubmitPhase.submitting;
    final today = DateTime.now();
    final firstDate = DateTime(today.year, today.month, today.day);
    final lastDate = DateTime(today.year + 3, 12, 31);
    return Form(
      key: _formKey,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _title,
            enabled: !submitting,
            maxLength: 100,
            textInputAction: TextInputAction.next,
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
            validator: (v) => v == null ? '開始日時を選んでください' : null,
          ),
          const SizedBox(height: 16),
          DateTimeFormField(
            label: '終了日時(任意)',
            value: _end,
            firstDate: firstDate,
            lastDate: lastDate,
            clearable: true,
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
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => CodeRegisterSheet.show(context),
            child: const Text('掲載者コードをお持ちの方はこちら'),
          ),
        ],
      ),
    );
  }
}
