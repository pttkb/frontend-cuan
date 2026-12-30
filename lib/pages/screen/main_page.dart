import 'package:cuan_app/components/bottom_navigation_item.dart';
import 'package:cuan_app/components/lazy_tab_stack.dart';
import 'package:cuan_app/pages/screen/community_page.dart';
import 'package:cuan_app/pages/screen/home_page.dart';
import 'package:cuan_app/pages/screen/market_page.dart';
import 'package:cuan_app/pages/screen/modul_page.dart';
import 'package:cuan_app/pages/screen/news_page.dart';
import 'package:cuan_app/pages/screen/research_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  int _index = 0;

  late final List<Widget> _pages = const [
    HomePage(),
    MarketPage(), // MarketPage()
    ModulPage(), // ModalPage()
    ResearchPage(), // ResearchPage()
    NewsPage(),
    CommunityPage(), // CommunityPage()
  ];

  static const _items = <NavItem>[
    NavItem(icon: Icons.home_outlined, selectedIcon: Icons.home, label: 'Home'),
    NavItem(
      icon: Icons.show_chart_outlined,
      selectedIcon: Icons.show_chart,
      label: 'Market',
    ),
    NavItem(
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet,
      label: 'Modul',
    ),

    NavItem(
      icon: Icons.science_outlined,
      selectedIcon: Icons.science,
      label: 'Journal',
    ),
    NavItem(
      icon: Icons.newspaper_outlined,
      selectedIcon: Icons.newspaper,
      label: 'News',
    ),
    NavItem(
      icon: Icons.people_outline,
      selectedIcon: Icons.people,
      label: 'Community',
    ),
  ];

  void _select(int i) {
    if (i == _index) return;
    HapticFeedback.selectionClick();
    setState(() => _index = i);
  }

  @override
  Widget build(BuildContext context) {
    // Back Android di tab selain Home: kembali ke Home dulu, bukan keluar app.
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: Scaffold(
        // Halaman tab dibangun sekali lalu tetap hidup (scroll, filter, data
        // tidak hilang). Tanpa extendBody: isi berakhir di atas menu bawah,
        // jadi tidak perlu spacer manual.
        body: LazyTabStack(index: _index, children: _pages),
        bottomNavigationBar: CuanNavigationBar(
          items: _items,
          currentIndex: _index,
          onTap: _select,
          iconSize: 22,
        ),
      ),
    );
  }
}
