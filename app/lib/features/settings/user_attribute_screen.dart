import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/api/api_error.dart';
import 'attribute_options.dart';
import 'settings_providers.dart';
import 'widgets/family_section.dart';
import 'widgets/multi_choice_chips.dart';
import 'widgets/option_dropdown.dart';

/// S-15 利用者属性(任意・匿名・すべて選択式)。自由記述欄は持たない。
/// 掲載申請の連絡先とは結びつけない。
class UserAttributeScreen extends ConsumerStatefulWidget {
  const UserAttributeScreen({super.key});

  @override
  ConsumerState<UserAttributeScreen> createState() =>
      _UserAttributeScreenState();
}

class _UserAttributeScreenState extends ConsumerState<UserAttributeScreen> {
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log(AnalyticsEvents.screenView, {
      AnalyticsKeys.screen: AnalyticsScreens.userAttribute,
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await ref.read(attributeDraftProvider.notifier).save();
      messenger.showSnackBar(const SnackBar(content: Text('保存しました')));
      if (mounted) navigator.pop();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final draft = ref.watch(attributeDraftProvider);
    final notifier = ref.read(attributeDraftProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text('利用者属性')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'アプリ改善と利用層の把握のために使います。入力は任意です。個人を特定する情報は取得しません',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(height: 24),
          const FamilySection(),
          const SizedBox(height: 24),
          OptionDropdown<String>(
            label: '年代',
            value: draft.ageBand,
            options: [
              for (final o in kAgeBandOptions) (value: o.value, label: o.label),
            ],
            onChanged: notifier.setAgeBand,
          ),
          const SizedBox(height: 16),
          OptionDropdown<String>(
            label: 'お住まいの市町',
            value: draft.municipality,
            options: [
              for (final o in kMunicipalityOptions)
                (value: o.value, label: o.label),
            ],
            onChanged: notifier.setMunicipality,
          ),
          const SizedBox(height: 24),
          Text('興味のあるカテゴリ(複数選択可)', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          MultiChoiceChips(
            options: kInterestOptions,
            selected: draft.interests,
            onToggle: notifier.toggleInterest,
          ),
          const SizedBox(height: 32),
          FilledButton(
            onPressed: _saving || draft.isEmpty ? null : _save,
            child: const Text('保存'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('入力しない'),
          ),
        ],
      ),
    );
  }
}
