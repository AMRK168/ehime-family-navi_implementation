import 'package:flutter/material.dart';

import '../../app/main_navigation_providers.dart';
import 'widgets/locked_page_body.dart';

/// S-13 LocaLens(準備中)。機能は持たず、Instagram へ誘導するだけ。API は呼ばない。
class LocaLensLockedScreen extends StatelessWidget {
  const LocaLensLockedScreen({super.key});

  static final Uri _instagramWeb = Uri.parse('https://www.instagram.com/');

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
          '体験の共有・発信は、当面Instagramをご利用ください。',
      buttonLabel: 'Instagramを開く',
      webUri: _instagramWeb,
    );
  }
}
