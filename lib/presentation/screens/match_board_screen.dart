import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../di/app_scope.dart';
import '../settings/app_settings.dart';
import '../theme/app_colors.dart';
import '../widgets/match_history_widgets.dart';
import 'match_history_screen.dart' show LayoutScale;

/// 試合の組み合わせだけを画面いっぱいに映す「試合ボード」。
///
/// 体育館で離れて見るとき用。上下の帯とボタンを隠し、空いた分だけ
/// 名前を大きくする。休憩中の人も、下に大きめの文字で並べる。
/// 見るだけの画面なので、選手の入れ替えはしない。
class MatchBoardScreen extends StatefulWidget {
  /// 映す試合の番号（[Session.index]）。
  final int sessionIndex;

  const MatchBoardScreen({super.key, required this.sessionIndex});

  /// 試合ボードを開く。下のタブも隠すため、いちばん外側の画面に重ねる。
  static Future<void> open(BuildContext context, int sessionIndex) {
    return Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => MatchBoardScreen(sessionIndex: sessionIndex),
      ),
    );
  }

  @override
  State<MatchBoardScreen> createState() => _MatchBoardScreenState();
}

class _MatchBoardScreenState extends State<MatchBoardScreen> {
  static const double _barHeight = 40;
  static const double _padding = 8;

  @override
  void initState() {
    super.initState();
    // スマホ・タブレットのアプリでは、時計や戻るボタンの帯も隠す。
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notifier = AppScope.of(context).sessionNotifier;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: notifier,
          builder: (context, _) {
            final session = notifier.sessions
                .where((s) => s.index == widget.sessionIndex)
                .firstOrNull;
            return Column(
              children: [
                SizedBox(
                  height: _barHeight,
                  child: Row(
                    children: [
                      const SizedBox(width: 16),
                      Text(
                        session == null ? '' : '第${session.index}試合',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w900,
                          color: AppColors.text,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: '全画面を閉じる',
                        icon: const Icon(Icons.fullscreen_exit),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: session == null
                      ? const Center(child: Text('この試合は削除されました'))
                      : LayoutBuilder(builder: (context, viewport) {
                          final scale = viewport
                              .calculateMatchScale(session.games.length);
                          return SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(
                                _padding, 0, _padding, _padding),
                            child: ConstrainedBox(
                              // 名前が幅で決まり高さが余るときは、上下の中央に置く。
                              constraints: BoxConstraints(
                                minHeight:
                                    max(0.0, viewport.maxHeight - _padding),
                              ),
                              child: Center(
                                child: GamesArea(
                                  session: session,
                                  allSessions: notifier.sessions,
                                  pool: notifier.getPlayerStatsPoolUpToSession(
                                      session.index),
                                  scale: scale,
                                  screenWidth: max(
                                      0.0, viewport.maxWidth - _padding * 2),
                                  availableHeight:
                                      max(0.0, viewport.maxHeight - _padding),
                                  onPlayerTap: (_) {},
                                  onPlayerLongPress: (_) {},
                                  showPairInfo: appSettings.value.showPairCount,
                                ),
                              ),
                            ),
                          );
                        }),
                ),
                if (session != null && session.restingPlayers.isNotEmpty)
                  RestingFontScale(
                    scale: 1.25,
                    child: RestingContainer(
                      session: session,
                      pool:
                          notifier.getPlayerStatsPoolUpToSession(session.index),
                      scale: 1,
                      maxWidth: MediaQuery.sizeOf(context).width,
                      // 離れて見る画面なので、2行まで折り返して全員を出す。
                      maxLines: 2,
                      onPlayerTap: (_) {},
                      onPlayerLongPress: (_) {},
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
