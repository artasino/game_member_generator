import 'package:material_ui/material_ui.dart';
import 'package:game_member_generator/presentation/screens/shuttle_calculation_screen.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../di/app_scope.dart';
import '../settings/app_settings.dart';
import 'match_history_screen.dart';
import 'other_screen.dart';
import 'player_list_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  /// 試合のタブの位置。
  static const _matchTab = 1;

  int _selectedIndex = 0;
  late final AppLifecycleListener _lifecycle;
  bool? _wakelockOn;

  @override
  void initState() {
    super.initState();
    appSettings.addListener(_applyWakelock);
    // ブラウザでは、タブを離れると画面を消さない指定が外れる。戻ったらかけ直す。
    _lifecycle = AppLifecycleListener(onResume: () {
      _wakelockOn = null;
      _applyWakelock();
    });
  }

  @override
  void dispose() {
    appSettings.removeListener(_applyWakelock);
    _lifecycle.dispose();
    super.dispose();
  }

  /// 設定がオンで試合のタブを開いている間は、画面を消さない。
  void _applyWakelock() {
    final on = appSettings.value.keepScreenOn && _selectedIndex == _matchTab;
    if (on == _wakelockOn) return;
    _wakelockOn = on;
    WakelockPlus.toggle(enable: on).catchError((Object e) {
      // 対応していない環境では何もしない。
      debugPrint('Wakelock is not available: $e');
    });
  }

  void _selectTab(int index) {
    setState(() => _selectedIndex = index);
    _applyWakelock();
  }

  late List<Widget> _screens;
  bool _isInitialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isInitialized) return;
    final repositories = AppScope.of(context).repositories;
    _screens = [
      const PlayerListScreen(),
      const MatchHistoryScreen(),
      ShuttleCalculationScreen(
        shuttleRepository: repositories.shuttleUsageRepository,
        stockRepository: repositories.shuttleStockRepository,
        expenseRepository: repositories.expenseRepository,
      ),
      const OtherScreen(),
    ];
    _isInitialized = true;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: _screens,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: _selectTab,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.people),
              label: 'メンバー',
            ),
            NavigationDestination(
              icon: const Icon(Symbols.badminton),
              label: '試合',
            ),
            NavigationDestination(
              icon: const Icon(Icons.currency_yen),
              label: '費用計算',
            ),
            NavigationDestination(
              icon: const Icon(Icons.more_horiz),
              label: 'その他',
            ),
          ],
        ),
      ),
    );
  }
}
