import 'package:flutter/material.dart';

import '../../app/main_navigation_providers.dart';
import 'instagram/instagram_launcher.dart';
import 'instagram/instagram_post_sheet.dart';
import 'widgets/locked_page_body.dart';

/// S-13 LocaLens(準備中)。機能は持たず、Instagram への投稿へ誘導する。
/// ボタンで、投稿に載せるイベント(任意)を選んで投稿文を用意する画面を出し、Instagram の新規投稿画面を開く。
class LocaLensLockedScreen extends StatelessWidget {
  const LocaLensLockedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return LockedPageBody(
      tab: MainTab.localens,
      page: 'localens',
      target: 'instagram',
      icon: Icons.photo_camera,
      title: 'みんなの体験(LocaLens)は準備中です',
      description:
          '安全にご利用いただくための準備を進めています。公開まで今しばらくお待ちください。\n'
          '体験の共有・発信は、当面Instagramをご利用ください。'
          'イベント情報の入った投稿文を用意してから、Instagramの投稿画面を開きます。',
      buttonLabel: 'Instagramに投稿する',
      webUri: kInstagramWebUri,
      onPressed: showInstagramPostSheet,
    );
  }
}
