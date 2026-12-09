import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../domain/entities/gender.dart';
import '../../domain/entities/player.dart';
import 'text_file_exchange.dart';

class PlayerExchangeService {
  final TextFileExchange _files = const TextFileExchange();

  /// クリップボードにJSONをエクスポート
  Future<void> exportToClipboard(List<Player> players) async {
    if (players.isEmpty) return;
    try {
      final jsonString = jsonEncode(players.map((p) => p.toJson()).toList());
      await Clipboard.setData(ClipboardData(text: jsonString));
    } catch (error, stackTrace) {
      _debugLogError('exportToClipboard', error, stackTrace);
      rethrow;
    }
  }

  /// クリップボードからJSONをパース
  Future<List<Player>?> importFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    if (data == null || data.text == null || data.text!.isEmpty) return null;

    try {
      final decoded = jsonDecode(data.text!);
      if (decoded is List) {
        return decoded
            .map(
              (item) => Player.fromJson(
                Map<String, dynamic>.from(item as Map),
              ),
            )
            .toList();
      }
      debugPrint(
        '[PlayerExchangeService] importFromClipboard: decoded JSON is not a List.',
      );
    } catch (error, stackTrace) {
      _debugLogError('importFromClipboard', error, stackTrace);
    }
    return null;
  }

  /// ファイル(JSON/CSV)をエクスポート
  Future<void> exportToFile(List<Player> players, String format) async {
    if (players.isEmpty) return;
    try {
      final String extension = format == 'json' ? 'json' : 'csv';
      final String fileName =
          'players_${DateTime.now().millisecondsSinceEpoch}.$extension';
      String content = '';

      if (format == 'json') {
        content = jsonEncode(players.map((p) => p.toJson()).toList());
      } else {
        final List<List<dynamic>> rows = [
          [
            'id',
            'name',
            'yomigana',
            'gender',
            'isActive',
            'isMustRest',
            'isEarlyDeparture',
            'excludedPartnerId',
            'lateArrivalRound',
            'sameGenderPartnerId',
            'mixedPartnerId',
          ]
        ];
        for (var p in players) {
          rows.add([
            p.id,
            p.name,
            p.yomigana,
            p.gender.index,
            p.isActive ? 1 : 0,
            p.isMustRest ? 1 : 0,
            p.isEarlyDeparture ? 1 : 0,
            p.excludedPartnerId ?? '',
            p.lateArrivalRound ?? '',
            p.sameGenderPartnerId ?? '',
            p.mixedPartnerId ?? '',
          ]);
        }
        content = Csv().encode(rows);
      }

      final saved = await _files.save(
        content: content,
        fileName: fileName,
        extension: extension,
        mimeType: format == 'json' ? 'application/json' : 'text/csv',
      );
      if (!saved) {
        debugPrint(
          '[PlayerExchangeService] exportToFile: save dialog was canceled.',
        );
      }
    } catch (error, stackTrace) {
      _debugLogError('exportToFile', error, stackTrace);
      rethrow;
    }
  }

  /// ファイルからインポート
  Future<List<Player>?> importFromFile() async {
    try {
      final file = await _files.pick(const ['json', 'csv']);
      if (file == null) {
        debugPrint(
          '[PlayerExchangeService] importFromFile: picker canceled or file unavailable.',
        );
        return null;
      }
      final extension = file.extension;
      final content = file.content;
      final players =
          parsePlayersForImport(content: content, extension: extension);
      if (players == null) {
        debugPrint(
          '[PlayerExchangeService] importFromFile: failed to parse file.'
          ' extension=$extension, name=${file.name}, size=${file.size}',
        );
      }
      return players;
    } catch (error, stackTrace) {
      _debugLogError('importFromFile', error, stackTrace);
    }
    return null;
  }

  @visibleForTesting
  List<Player>? parsePlayersForImport({
    required String content,
    String? extension,
  }) {
    // Web では拡張子が取れないケースがあるため、JSON/CSV を順にフォールバック判定する
    final normalized = _removeUtf8Bom(content);

    if (extension == 'json' || extension == null || extension.isEmpty) {
      final jsonPlayers = _parseJsonPlayers(normalized);
      if (jsonPlayers != null) return jsonPlayers;
    }

    if (extension == 'csv' || extension == null || extension.isEmpty) {
      return _parseCsvPlayers(normalized);
    }

    return null;
  }

  List<Player>? _parseJsonPlayers(String content) {
    try {
      final decoded = jsonDecode(content);
      if (decoded is! List) {
        debugPrint(
          '[PlayerExchangeService] _parseJsonPlayers: decoded JSON is not a List.',
        );
        return null;
      }
      return decoded
          .map(
            (item) => Player.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
    } catch (error, stackTrace) {
      _debugLogError('_parseJsonPlayers', error, stackTrace);
      return null;
    }
  }

  List<Player>? _parseCsvPlayers(String content) {
    try {
      final List<List<dynamic>> rows = Csv().decode(content);
      if (rows.length <= 1) {
        debugPrint(
          '[PlayerExchangeService] _parseCsvPlayers: CSV has no data rows.',
        );
        return null;
      }

      return rows.sublist(1).map((row) {
        final isEarlyDeparture =
            row.length > 7 && (int.tryParse(row[6].toString()) ?? 0) == 1;
        final excludedPartnerIdIdx = row.length > 7 ? 7 : 6;
        final arrivalRound =
            row.length > 8 ? int.tryParse(row[8].toString()) : null;
        String? optionalId(int index) =>
            row.length > index && row[index].toString().isNotEmpty
                ? row[index].toString()
                : null;
        return Player(
          sameGenderPartnerId: optionalId(9),
          mixedPartnerId: optionalId(10),
          id: row[0].toString(),
          name: row[1].toString(),
          yomigana: row[2].toString(),
          gender: Gender.values[int.tryParse(row[3].toString()) ?? 0],
          isActive: (int.tryParse(row[4].toString()) ?? 1) == 1,
          isMustRest: (int.tryParse(row[5].toString()) ?? 0) == 1,
          isEarlyDeparture: isEarlyDeparture,
          lateArrivalRound:
              arrivalRound != null && arrivalRound > 0 ? arrivalRound : null,
          excludedPartnerId: row.length > excludedPartnerIdIdx &&
                  row[excludedPartnerIdIdx].toString().isNotEmpty
              ? row[excludedPartnerIdIdx].toString()
              : null,
        );
      }).toList();
    } catch (error, stackTrace) {
      _debugLogError('_parseCsvPlayers', error, stackTrace);
      return null;
    }
  }

  String _removeUtf8Bom(String content) {
    if (content.isNotEmpty && content.codeUnitAt(0) == 0xFEFF) {
      return content.substring(1);
    }
    return content;
  }

  void _debugLogError(
    String context,
    Object error,
    StackTrace stackTrace,
  ) {
    debugPrint('[PlayerExchangeService] $context error: $error');
    debugPrint(stackTrace.toString());
  }
}
