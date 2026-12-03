import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart';
import 'matches_screen.dart';
import 'missions_screen.dart';
import 'party_screen.dart';
import 'profile_screen.dart';
import 'store_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  /// 하단 네비게이션 탭 인덱스 상수
  static const int homeTab = 0;
  static const int missionsTab = 1;
  static const int matchesTab = 2;
  static const int partyTab = 3;
  static const int storeTab = 4;
  static const int profileTab = 5;

  /// 하위 화면(홈 등)에서 특정 탭으로 즉시 전환. MainShell 하위면 true 반환
  /// [scrollToKey]가 지정되면 전환 후 해당 위젯 위치로 부드럽게 스크롤한다.
  static bool switchTo(
    BuildContext context,
    int tabIndex, {
    GlobalKey? scrollToKey,
  }) {
    final state = context.findAncestorStateOfType<_MainShellState>();
    if (state == null) return false;
    state._setTab(tabIndex, scrollToKey: scrollToKey);
    return true;
  }

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  late final List<ScrollController> _scrollControllers = List.generate(
    _pages.length,
    (_) => ScrollController(),
  );

  @override
  void dispose() {
    for (final c in _scrollControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _setTab(int i, {GlobalKey? scrollToKey}) {
    if (_index == i) {
      if (scrollToKey != null) {
        _scrollToKey(scrollToKey);
      } else {
        _scrollTabToTop(i);
      }
      return;
    }
    setState(() => _index = i);
    if (scrollToKey != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToKey(scrollToKey);
      });
    }
  }

  void _scrollToKey(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      alignment: 0.06,
    );
  }

  /// 현재 선택된 탭을 다시 눌렀을 때 해당 탭의 스크롤을 최상단으로 부드럽게 이동
  void _scrollTabToTop(int i) {
    if (i < 0 || i >= _scrollControllers.length) return;
    final ctrl = _scrollControllers[i];
    if (!ctrl.hasClients) return;
    for (final pos in List<ScrollPosition>.from(ctrl.positions)) {
      if (pos.pixels > 0) {
        pos.animateTo(
          0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  static const _pages = [
    HomeScreen(),
    MissionsScreen(),
    MatchesScreen(),
    PartyScreen(),
    StoreScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final claimable = s.claimableMissionCount;

    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          for (var i = 0; i < _pages.length; i++)
            PrimaryScrollController(
              controller: _scrollControllers[i],
              child: _pages[i],
            ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: _setTab,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: '홈',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: claimable > 0,
              label: Text('$claimable'),
              backgroundColor: AppColors.teal,
              textColor: Colors.black,
              child: const Icon(Icons.assignment_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: claimable > 0,
              label: Text('$claimable'),
              backgroundColor: AppColors.teal,
              textColor: Colors.black,
              child: const Icon(Icons.assignment),
            ),
            label: '미션',
          ),
          const NavigationDestination(
            icon: Icon(Icons.sports_esports_outlined),
            selectedIcon: Icon(Icons.sports_esports),
            label: '매치',
          ),
          const NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups),
            label: '파티',
          ),
          const NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront),
            label: '스토어',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '내 정보',
          ),
        ],
      ),
    );
  }
}
