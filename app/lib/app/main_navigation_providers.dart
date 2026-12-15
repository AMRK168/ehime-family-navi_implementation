import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analytics/analytics_events.dart';
import '../core/session/business_providers.dart';

/// タブの種類。ラベル・アイコン・画面IDをここに集約する。
enum MainTab {
  home('ホーム', Icons.home_outlined, Icons.home, AnalyticsScreens.home),
  schedule(
    'スケジュール',
    Icons.calendar_month_outlined,
    Icons.calendar_month,
    AnalyticsScreens.schedule,
  ),
  group(
    'グループ',
    Icons.groups_outlined,
    Icons.groups,
    AnalyticsScreens.groupLocked,
  ),
  localens(
    'LocaLens',
    Icons.photo_camera_outlined,
    Icons.photo_camera,
    AnalyticsScreens.localensLocked,
  ),
  submit(
    'イベント掲載',
    Icons.edit_calendar_outlined,
    Icons.edit_calendar,
    AnalyticsScreens.eventSubmit,
  ),

  /// 事業者のときだけ出る(`isBusinessProvider`)。
  listings(
    '掲載管理',
    Icons.list_alt_outlined,
    Icons.list_alt,
    AnalyticsScreens.myListings,
  );

  const MainTab(this.label, this.icon, this.selectedIcon, this.screenId);

  final String label;
  final IconData icon;
  final IconData selectedIcon;

  /// `screen_view` に記録する画面ID。
  final String screenId;
}

/// 現在表示するタブ一覧。事業者なら末尾に [MainTab.listings] が付く。
/// 取り直しの間は前の値を使う(タブがちらつかないように)。
final mainTabsProvider = Provider<List<MainTab>>((ref) {
  final isBusiness = ref.watch(isBusinessProvider).valueOrNull ?? false;
  return [
    MainTab.home,
    MainTab.schedule,
    MainTab.group,
    MainTab.localens,
    MainTab.submit,
    if (isBusiness) MainTab.listings,
  ];
});

class SelectedTabNotifier extends Notifier<MainTab> {
  @override
  MainTab build() => MainTab.home;

  void select(MainTab tab) => state = tab;
}

/// 選択中のタブ。他画面からタブを切り替えるときは `.notifier.select(MainTab.xxx)`。
final selectedTabProvider = NotifierProvider<SelectedTabNotifier, MainTab>(
  SelectedTabNotifier.new,
);
