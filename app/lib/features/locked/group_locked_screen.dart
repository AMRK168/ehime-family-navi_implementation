import 'package:flutter/material.dart';

import '../../app/main_navigation_providers.dart';
import 'widgets/locked_page_body.dart';

/// S-12 グループ(準備中)。機能は持たず、LINE へ誘導するだけ。API は呼ばない。
class GroupLockedScreen extends StatelessWidget {
  const GroupLockedScreen({super.key});

  static final Uri _lineWeb = Uri.parse('https://line.me/R/');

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
