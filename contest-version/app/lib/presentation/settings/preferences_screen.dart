import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/user_preferences.dart';

/// プロフィール嗜好設定画面
///
/// ユーザーが家族構成・住所・興味カテゴリを入力し、
/// サーバーに保存する。AIおすすめエンジンの入力として使用される。
class PreferencesScreen extends ConsumerStatefulWidget {
  const PreferencesScreen({super.key});

  @override
  ConsumerState<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends ConsumerState<PreferencesScreen> {
  final _addressController = TextEditingController();
  List<FamilyMemberPref> _familyMembers = [];
  Set<String> _selectedInterests = {};
  bool _isLoading = true;
  bool _isSaving = false;

  /// 選択可能な興味カテゴリ
  static const List<String> _interestCategories = [
    'アウトドア',
    'インドア',
    '芸術',
    '体験イベント',
    'アトラクション',
  ];

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  @override
  void dispose() {
    _addressController.dispose();
    super.dispose();
  }

  /// サーバーから保存済みのプロフィール嗜好を読み込む
  Future<void> _loadPreferences() async {
    try {
      final service = ref.read(preferencesServiceProvider);
      final prefs = await service.getPreferences();
      if (mounted) {
        setState(() {
          _familyMembers = List.from(prefs.familyMembers);
          _addressController.text = prefs.address ?? '';
          _selectedInterests = Set.from(prefs.interests);
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// プロフィール嗜好をサーバーに保存する
  Future<void> _savePreferences() async {
    setState(() => _isSaving = true);
    try {
      final service = ref.read(preferencesServiceProvider);
      final prefs = UserPreferences(
        familyMembers: _familyMembers,
        address: _addressController.text.trim().isEmpty
            ? null
            : _addressController.text.trim(),
        interests: _selectedInterests.toList(),
      );
      await service.savePreferences(prefs);
      // おすすめイベントを再取得するためproviderをinvalidate
      ref.invalidate(recommendedEventsProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('保存しました')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('保存に失敗しました'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  /// 家族メンバー追加ダイアログ
  void _showAddMemberDialog() {
    final nameController = TextEditingController();
    final ageController = TextEditingController();
    String selectedRole = 'child';

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('家族メンバー追加'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: '名前',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ageController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '年齢',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedRole,
                decoration: const InputDecoration(
                  labelText: '続柄',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'parent', child: Text('親')),
                  DropdownMenuItem(value: 'child', child: Text('子ども')),
                  DropdownMenuItem(value: 'partner', child: Text('パートナー')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => selectedRole = value);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                final age = int.tryParse(ageController.text.trim()) ?? 0;
                if (name.isNotEmpty) {
                  setState(() {
                    _familyMembers.add(FamilyMemberPref(
                      name: name,
                      age: age,
                      role: selectedRole,
                    ));
                  });
                  Navigator.pop(dialogContext);
                }
              },
              child: const Text('追加'),
            ),
          ],
        ),
      ),
    );
  }

  /// 続柄のラベルを返す
  String _roleLabel(String role) {
    switch (role) {
      case 'parent':
        return '親';
      case 'child':
        return '子ども';
      case 'partner':
        return 'パートナー';
      default:
        return role;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('プロフィール嗜好設定'),
        centerTitle: true,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ─── 家族構成セクション ───
                _buildSectionHeader('家族構成'),
                const SizedBox(height: 8),
                ..._familyMembers.asMap().entries.map((entry) {
                  final index = entry.key;
                  final member = entry.value;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: const Icon(Icons.person),
                      title: Text(member.name),
                      subtitle: Text(
                        '${member.age}歳 ・ ${_roleLabel(member.role)}',
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () {
                          setState(() {
                            _familyMembers.removeAt(index);
                          });
                        },
                      ),
                    ),
                  );
                }),
                OutlinedButton.icon(
                  onPressed: _showAddMemberDialog,
                  icon: const Icon(Icons.add),
                  label: const Text('メンバー追加'),
                ),
                const SizedBox(height: 24),

                // ─── 住所セクション ───
                _buildSectionHeader('住所（市区町村）'),
                const SizedBox(height: 8),
                TextField(
                  controller: _addressController,
                  decoration: const InputDecoration(
                    hintText: '例: 松山市',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 24),

                // ─── 興味カテゴリセクション ───
                _buildSectionHeader('興味カテゴリ'),
                const SizedBox(height: 8),
                ..._interestCategories.map((category) {
                  return CheckboxListTile(
                    title: Text(category),
                    value: _selectedInterests.contains(category),
                    onChanged: (checked) {
                      setState(() {
                        if (checked == true) {
                          _selectedInterests.add(category);
                        } else {
                          _selectedInterests.remove(category);
                        }
                      });
                    },
                  );
                }),
                const SizedBox(height: 32),

                // ─── 保存ボタン ───
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: _isSaving ? null : _savePreferences,
                    child: _isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Text('保存'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.bold,
          ),
    );
  }
}
