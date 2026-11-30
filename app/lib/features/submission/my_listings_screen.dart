import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/prefs_providers.dart';
import '../../models/event.dart';
import '../common/widgets/async_value_view.dart';
import 'lister_guard.dart';
import 'submission_providers.dart';
import 'widgets/listing_edit_sheet.dart';
import 'widgets/listing_tile.dart';

/// S-11 掲載管理(タブ画面。掲載者コード登録済みのときだけ出る)。
class MyListingsScreen extends ConsumerWidget {
  const MyListingsScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(myListingsProvider);
    try {
      await ref.read(myListingsProvider.future);
    } on Object {
      // エラーは一覧側の表示に任せる。
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // コードが運営側で無効になっていたら、端末のコードを消してタブを隠す。
    ref.listen(myListingsProvider, (previous, next) {
      if (next.hasError && isListerForbidden(next.error)) {
        revokeListerCode(
          ref.read(listerCodeProvider.notifier),
          ScaffoldMessenger.of(context),
        );
      }
    });
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                '掲載管理',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _refresh(ref),
                child: AsyncValueView<List<Event>>(
                  value: ref.watch(myListingsProvider),
                  onRetry: () => ref.invalidate(myListingsProvider),
                  emptyMessage: '掲載中のイベントはありません',
                  emptyIcon: Icons.event_note_outlined,
                  data: (events) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      for (final e in events)
                        ListingTile(
                          event: e,
                          onEdit: () => ListingEditSheet.show(context, e),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
