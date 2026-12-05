import '../entities/expense_item.dart';
import '../entities/gender.dart';
import '../entities/player.dart';

typedef ExpenseSettlement = ({
  int maleSuggested,
  int femaleSuggested,
  int maleCollection,
  int femaleCollection,
  int totalCollection,
  double balance,
  double unallocatedAmount,
  Map<String, double> payerTotals,
});

ExpenseSettlement calculateExpenseSettlement({
  required List<ExpenseEntry> entries,
  required List<Player> activePlayers,
  required bool useGenderSplit,
  int? manualMaleCollection,
  int? manualFemaleCollection,
}) {
  final totalAmount = entries.fold(0.0, (sum, entry) => sum + entry.total);
  final maleCount = activePlayers.where((p) => p.gender == Gender.male).length;
  final femaleCount =
      activePlayers.where((p) => p.gender == Gender.female).length;
  final totalCount = maleCount + femaleCount;

  double maleShare = 0;
  double femaleShare = 0;
  double unallocatedAmount = 0;

  if (!useGenderSplit) {
    final perPerson = totalCount > 0 ? totalAmount / totalCount : 0.0;
    if (totalCount == 0) unallocatedAmount = totalAmount;
    maleShare = perPerson;
    femaleShare = perPerson;
  } else {
    for (var entry in entries) {
      final amount = entry.total;
      switch (entry.target) {
        case SplitTarget.all:
          if (totalCount > 0) {
            final share = amount / totalCount;
            maleShare += share;
            femaleShare += share;
          } else {
            unallocatedAmount += amount;
          }
        case SplitTarget.male:
          if (maleCount > 0) {
            maleShare += amount / maleCount;
          } else {
            unallocatedAmount += amount;
          }
        case SplitTarget.female:
          if (femaleCount > 0) {
            femaleShare += amount / femaleCount;
          } else {
            unallocatedAmount += amount;
          }
      }
    }
  }

  final mSuggested = maleShare.ceil();
  final fSuggested = femaleShare.ceil();

  final mCol = manualMaleCollection ?? ((mSuggested / 100).ceil() * 100);
  final fCol = manualFemaleCollection ?? ((fSuggested / 100).ceil() * 100);
  final totalCollection = (mCol * maleCount) + (fCol * femaleCount);
  final balance = totalCollection - totalAmount;

  final Map<String, double> payerTotals = {};
  final nameById = {for (final p in activePlayers) p.id: p.name};
  for (final entry in entries) {
    final payerName = nameById[entry.payerId] ?? '未設定';
    payerTotals[payerName] = (payerTotals[payerName] ?? 0) + entry.total;
  }

  return (
    maleSuggested: mSuggested,
    femaleSuggested: fSuggested,
    maleCollection: mCol,
    femaleCollection: fCol,
    totalCollection: totalCollection,
    balance: balance,
    unallocatedAmount: unallocatedAmount,
    payerTotals: Map.unmodifiable(payerTotals),
  );
}
