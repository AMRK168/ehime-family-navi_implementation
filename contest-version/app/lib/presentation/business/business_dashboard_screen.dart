import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/work_experience_listing.dart';

/// 事業者管理画面
/// スポット情報管理、投稿管理、Instagram連携状態、職場体験受入設定を含む。
class BusinessDashboardScreen extends ConsumerStatefulWidget {
  const BusinessDashboardScreen({super.key});

  @override
  ConsumerState<BusinessDashboardScreen> createState() =>
      _BusinessDashboardScreenState();
}

class _BusinessDashboardScreenState
    extends ConsumerState<BusinessDashboardScreen> {
  bool _workExperienceEnabled = false;

  // 職場体験入力用
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _maxParticipantsController = TextEditingController(text: '5');
  final Set<TargetGrade> _selectedGrades = {};
  final List<DateTime> _selectedDates = [];
  DateTime? _listingStart;
  DateTime? _listingEnd;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _maxParticipantsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isInstagramLinked = ref.watch(instagramLinkedProvider);
    final instagramAccount = ref.watch(instagramAccountNameProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('事業者管理'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ─── スポット情報管理 ───
          _buildSectionHeader(context, 'スポット情報管理'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.store),
              title: const Text('スポット情報を編集'),
              subtitle: const Text('店名・住所・営業時間・設備情報'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('スポット編集画面は今後実装予定です')),
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // ─── 投稿管理 ───
          _buildSectionHeader(context, '投稿管理'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.article),
              title: const Text('投稿一覧'),
              subtitle: const Text('自店舗の投稿を管理'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('投稿管理画面は今後実装予定です')),
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // ─── Instagram連携状態 ───
          _buildSectionHeader(context, 'Instagram連携'),
          Card(
            child: ListTile(
              leading: Icon(
                Icons.camera_alt,
                color: isInstagramLinked ? Colors.purple : Colors.grey,
              ),
              title: const Text('Instagram連携'),
              subtitle: Text(
                isInstagramLinked
                    ? '連携中: @$instagramAccount'
                    : '未連携',
              ),
              trailing: Switch(
                value: isInstagramLinked,
                onChanged: (value) {
                  if (value) {
                    ref.read(instagramLinkedProvider.notifier).state = true;
                    ref.read(instagramAccountNameProvider.notifier).state =
                        'business_ehime';
                  } else {
                    ref.read(instagramLinkedProvider.notifier).state = false;
                    ref.read(instagramAccountNameProvider.notifier).state = '';
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ─── 職場体験受入設定 ───
          _buildSectionHeader(context, '職場体験受入設定'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('職場体験を受け入れる'),
                  subtitle: const Text('デフォルト: OFF'),
                  value: _workExperienceEnabled,
                  onChanged: (value) {
                    setState(() {
                      _workExperienceEnabled = value;
                    });
                  },
                ),
                if (_workExperienceEnabled) ...[
                  const Divider(),
                  _buildWorkExperienceForm(context),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
      ),
    );
  }

  /// 職場体験受入設定フォーム
  Widget _buildWorkExperienceForm(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 体験内容入力
          const Text('体験内容', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextFormField(
            controller: _titleController,
            decoration: const InputDecoration(
              hintText: '例：みかん収穫体験',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _descriptionController,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: '体験の詳細内容を記入',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),

          // 対象学年選択
          const Text('対象学年', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: TargetGrade.values.map((grade) {
              final isSelected = _selectedGrades.contains(grade);
              return FilterChip(
                label: Text(grade.label),
                selected: isSelected,
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _selectedGrades.add(grade);
                    } else {
                      _selectedGrades.remove(grade);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // 受入人数
          const Text('受入可能人数', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SizedBox(
            width: 100,
            child: TextFormField(
              controller: _maxParticipantsController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                suffixText: '人',
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 可能日カレンダー（プレースホルダー）
          const Text('受入可能日', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_today),
            label: Text(
              _selectedDates.isEmpty
                  ? '日付を選択'
                  : '${_selectedDates.length}日選択済み',
            ),
            onPressed: () => _selectDates(context),
          ),
          const SizedBox(height: 16),

          // 掲載希望期間
          const Text('掲載希望期間', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _selectDate(context, isStart: true),
                  child: Text(
                    _listingStart != null
                        ? '${_listingStart!.month}/${_listingStart!.day}'
                        : '開始日',
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('〜'),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _selectDate(context, isStart: false),
                  child: Text(
                    _listingEnd != null
                        ? '${_listingEnd!.month}/${_listingEnd!.day}'
                        : '終了日',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // 申請ボタン
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _submitApplication,
              child: const Text('申請する'),
            ),
          ),
        ],
      ),
    );
  }

  void _selectDates(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: '受入可能日を選択',
    );
    if (picked != null) {
      setState(() {
        if (!_selectedDates.any((d) =>
            d.year == picked.year &&
            d.month == picked.month &&
            d.day == picked.day)) {
          _selectedDates.add(picked);
        }
      });
    }
  }

  void _selectDate(BuildContext context, {required bool isStart}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _listingStart = picked;
        } else {
          _listingEnd = picked;
        }
      });
    }
  }

  void _submitApplication() {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('体験タイトルを入力してください')),
      );
      return;
    }
    if (_selectedGrades.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('対象学年を選択してください')),
      );
      return;
    }

    // モック: 申請成功
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('職場体験の掲載申請を送信しました。商工会の承認をお待ちください。'),
      ),
    );
  }
}
