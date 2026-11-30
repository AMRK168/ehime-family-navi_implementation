import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'share_links.dart';

/// アプリが起動した瞬間のURLのフラグメント(# の後ろ)。
///
/// Flutter Web は起動後にブラウザのURLを書き換える(#/ に戻す)ので、共有リンクの情報は
/// 起動の最初(main() の先頭)に読んで、ここに保持する。
/// 既定は現在のURL。main.dart が起動時の値で上書きする。
final initialFragmentProvider = Provider<String>((ref) => Uri.base.fragment);

/// 共有リンクで開かれたときの、開くべきイベントID。起動時のURLから決める。
/// タブシェル(`MainNavigation`)が表示されたら [consume] で取り出して詳細画面へ進む。
class PendingSharedEventNotifier extends Notifier<String?> {
  @override
  String? build() => eventIdFromFragment(ref.watch(initialFragmentProvider));

  /// 値を取り出して空にする(同じリンクで二重に遷移しない)。
  String? consume() {
    final id = state;
    state = null;
    return id;
  }
}

final pendingSharedEventProvider =
    NotifierProvider<PendingSharedEventNotifier, String?>(
      PendingSharedEventNotifier.new,
    );
