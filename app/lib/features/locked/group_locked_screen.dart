import 'package:flutter/material.dart';

import '../../app/main_navigation_providers.dart';
import 'widgets/locked_page_body.dart';

/// S-12 グループ(準備中)。機能は持たず、LINE へ誘導するだけ。API は呼ばない。
class GroupLockedScreen extends StatelessWidget {
  const GroupLockedScreen({super.key});

  /// LINE 公式の URL スキームで「トーク一覧」を開く(LINE アプリが開くだけ)。
  /// `https://line.me/R/` だけでは行き先が無く、LINE アプリが「最新バージョンにアップデートするか、
  /// URLを確認してください」と出した(Android で確認 2026-12-02)。
  /// https://developers.line.biz/ja/docs/line-login/using-line-url-scheme/
  static final Uri _lineWeb = Uri.parse('https://line.me/R/nv/chat');

  @override
  Widget build(BuildContext context) {
    return LockedPageBody(
      tab: MainTab.group,
      page: 'group',
      target: 'line',
      icon: Icons.groups,
      title: 'グループ機能は準備中です',
      description:
          '安全にご利用いただくための準備を進めています。公開まで今しばらくお待ちください。\n'
          '家族・グループの連絡は、当面LINEをご利用ください。',
      buttonLabel: 'LINEを開く',
      webUri: _lineWeb,
    );
  }
}
