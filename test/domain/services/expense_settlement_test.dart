import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/entities/expense_item.dart';
import 'package:game_member_generator/domain/entities/gender.dart';
import 'package:game_member_generator/domain/entities/player.dart';
import 'package:game_member_generator/domain/services/expense_settlement.dart';

void main() {
  final male = Player(id: 'm', name: '男子', yomigana: '', gender: Gender.male);
  final female =
      Player(id: 'f', name: '女子', yomigana: '', gender: Gender.female);
  final entry = ExpenseEntry(
    name: '場所代',
    type: ExpenseType.court,
    amount: 301,
    payerId: male.id,
    target: SplitTarget.female,
  );

  test('均等割は対象指定に関係なく配分し、集金額を100円単位で切り上げる', () {
    final result = calculateExpenseSettlement(
      entries: [entry],
      activePlayers: [male, female],
      useGenderSplit: false,
    );

    expect((result.maleSuggested, result.femaleSuggested), (151, 151));
    expect(result.totalCollection, 400);
    expect(result.balance, 99);
    expect(result.payerTotals, {'男子': 301});
  });

  test('集金額を設定した単位で切り上げる', () {
    for (final (unit, expected) in [
      (1, 151),
      (10, 160),
      (50, 200),
      (500, 500)
    ]) {
      final result = calculateExpenseSettlement(
        entries: [entry],
        activePlayers: [male, female],
        useGenderSplit: false,
        roundingUnit: unit,
      );
      expect(result.maleCollection, expected, reason: '$unit円単位');
    }
  });

  test('男女別では対象者がいない明細を未配分とする', () {
    final result = calculateExpenseSettlement(
      entries: [entry],
      activePlayers: [male],
      useGenderSplit: true,
    );

    expect(result.totalCollection, 0);
    expect(result.unallocatedAmount, 301);
    expect(result.unallocatedEntries, [entry]);
    expect(result.payerTotals, {'男子': 301});
  });

  test('男女別の集金額を手入力で上書きできる', () {
    final result = calculateExpenseSettlement(
      entries: [entry],
      activePlayers: [male, female],
      useGenderSplit: true,
      manualFemaleCollection: 350,
    );

    expect((result.maleSuggested, result.femaleSuggested), (0, 301));
    expect(result.totalCollection, 350);
    expect(result.unallocatedAmount, 0);
    expect(result.unallocatedEntries, isEmpty);
  });
}
