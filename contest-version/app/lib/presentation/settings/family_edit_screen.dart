import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/family_profile.dart';

/// 家族構成編集画面
/// 家族メンバーの追加・削除・編集ができる。
class FamilyEditScreen extends ConsumerStatefulWidget {
  const FamilyEditScreen({super.key});

  @override
  ConsumerState<FamilyEditScreen> createState() => _FamilyEditScreenState();
}

class _FamilyEditScreenState extends ConsumerState<FamilyEditScreen> {
  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(familyProfileProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('家族構成'),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddMemberDialog(context),
        child: const Icon(Icons.person_add),
      ),
      body: profile.members.isEmpty
          ? const Center(
              child: Text('家族メンバーがいません\n＋ボタンで追加してください',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey)),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: profile.members.length,
              itemBuilder: (context, index) {
                final member = profile.members[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: _roleColor(member.role),
                      child: Icon(_roleIcon(member.role), color: Colors.white),
                    ),
                    title: Text(member.name),
                    subtitle: Text('${member.age}歳 / ${_roleLabel(member.role)}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 編集ボタン
                        IconButton(
                          icon: const Icon(Icons.edit, size: 20),
                          onPressed: () =>
                              _showEditMemberDialog(context, index, member),
                        ),
                        // 削除ボタン
                        IconButton(
                          icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                          onPressed: () => _deleteMember(index),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  /// メンバー追加ダイアログ
  void _showAddMemberDialog(BuildContext context) {
    final nameController = TextEditingController();
    final ageController = TextEditingController();
    String selectedRole = 'child';

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('メンバー追加'),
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
                decoration: const InputDecoration(
                  labelText: '年齢',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedRole,
                decoration: const InputDecoration(
                  labelText: '役割',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'parent', child: Text('保護者')),
                  DropdownMenuItem(value: 'child', child: Text('子ども')),
                  DropdownMenuItem(value: 'grandparent', child: Text('祖父母')),
                  DropdownMenuItem(value: 'other', child: Text('その他')),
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
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                final age = int.tryParse(ageController.text.trim()) ?? 0;
                if (name.isEmpty) return;

                final profile = ref.read(familyProfileProvider);
                final newMembers = [
                  ...profile.members,
                  FamilyMember(name: name, age: age, role: selectedRole),
                ];
                ref.read(familyProfileProvider.notifier).state =
                    profile.copyWith(members: newMembers);
                Navigator.pop(context);
              },
              child: const Text('追加'),
            ),
          ],
        ),
      ),
    );
  }

  /// メンバー編集ダイアログ
  void _showEditMemberDialog(
      BuildContext context, int index, FamilyMember member) {
    final nameController = TextEditingController(text: member.name);
    final ageController = TextEditingController(text: member.age.toString());
    String selectedRole = member.role;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('メンバー編集'),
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
                decoration: const InputDecoration(
                  labelText: '年齢',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: selectedRole,
                decoration: const InputDecoration(
                  labelText: '役割',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'parent', child: Text('保護者')),
                  DropdownMenuItem(value: 'child', child: Text('子ども')),
                  DropdownMenuItem(value: 'grandparent', child: Text('祖父母')),
                  DropdownMenuItem(value: 'other', child: Text('その他')),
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
              onPressed: () => Navigator.pop(context),
              child: const Text('キャンセル'),
            ),
            FilledButton(
              onPressed: () {
                final name = nameController.text.trim();
                final age = int.tryParse(ageController.text.trim()) ?? 0;
                if (name.isEmpty) return;

                final profile = ref.read(familyProfileProvider);
                final newMembers = List<FamilyMember>.from(profile.members);
                newMembers[index] =
                    FamilyMember(name: name, age: age, role: selectedRole);
                ref.read(familyProfileProvider.notifier).state =
                    profile.copyWith(members: newMembers);
                Navigator.pop(context);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }

  /// メンバー削除
  void _deleteMember(int index) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('確認'),
        content: const Text('このメンバーを削除しますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              final profile = ref.read(familyProfileProvider);
              final newMembers = List<FamilyMember>.from(profile.members)
                ..removeAt(index);
              ref.read(familyProfileProvider.notifier).state =
                  profile.copyWith(members: newMembers);
              Navigator.pop(context);
            },
            child: const Text('削除'),
          ),
        ],
      ),
    );
  }

  Color _roleColor(String role) {
    switch (role) {
      case 'parent':
        return Colors.blue;
      case 'child':
        return Colors.orange;
      case 'grandparent':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  IconData _roleIcon(String role) {
    switch (role) {
      case 'parent':
        return Icons.person;
      case 'child':
        return Icons.child_care;
      case 'grandparent':
        return Icons.elderly;
      default:
        return Icons.person_outline;
    }
  }

  String _roleLabel(String role) {
    switch (role) {
      case 'parent':
        return '保護者';
      case 'child':
        return '子ども';
      case 'grandparent':
        return '祖父母';
      default:
        return 'その他';
    }
  }
}
