import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/diagnostics/crash_log.dart';
import '../../../core/storage/prefs_providers.dart';
import '../../common/format/date_format.dart';

/// 端末内のクラッシュログ閲覧(S-14)。サーバーへは送られない。
class CrashLogPage extends ConsumerStatefulWidget {
  const CrashLogPage({super.key});

  @override
  ConsumerState<CrashLogPage> createState() => _CrashLogPageState();
}

class _CrashLogPageState extends ConsumerState<CrashLogPage> {
  late CrashLog _log;
  late List<CrashEntry> _entries;

  @override
  void initState() {
    super.initState();
    _log = CrashLog(ref.read(localPrefsProvider));
    _entries = _log.read();
  }

  Future<void> _clear() async {
    await _log.clear();
    if (!mounted) return;
    setState(() => _entries = const []);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('クラッシュログ'),
        actions: [
          if (_entries.isNotEmpty)
            TextButton(onPressed: _clear, child: const Text('消去')),
        ],
      ),
      body: _entries.isEmpty
          ? Center(
              child: Text('記録はありません', style: theme.textTheme.bodyMedium),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _entries.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Text(
                    'この記録は端末内だけに保存され、運営には送信されません。',
                    style: theme.textTheme.bodySmall,
                  );
                }
                return _CrashTile(entry: _entries[i - 1]);
              },
            ),
    );
  }
}

class _CrashTile extends StatelessWidget {
  const _CrashTile({required this.entry});

  final CrashEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${formatDateTimeJa(entry.time)}  ${entry.type}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            SelectableText(entry.message, style: theme.textTheme.bodyMedium),
            if (entry.stack.isNotEmpty) ...[
              const SizedBox(height: 6),
              SelectableText(entry.stack, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}
