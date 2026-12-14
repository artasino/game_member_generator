import 'package:flutter_test/flutter_test.dart';
import 'package:game_member_generator/domain/services/attendance_quality.dart';

void main() {
  test('参加初回の人数を優先し、同数なら長い連続休みから減らす', () {
    expect(
        AttendanceQuality.compare(
            arrivals: 2, otherArrivals: 1, rests: [3], otherRests: []),
        isNegative);
    expect(
        AttendanceQuality.compare(
            arrivals: 1, otherArrivals: 1, rests: [2, 2], otherRests: [3]),
        isNegative);
    expect(AttendanceQuality.longestFirst([3, 2], [3]), isPositive);
    expect(AttendanceQuality.longestFirst([], []), 0);
  });

  test('男女枠が未確定なら最長の次に総人数を比較する', () {
    final a = [4, 2, 2];
    final b = [4, 3];
    expect(AttendanceQuality.forRotation(null)(a, b), isPositive);
    expect(AttendanceQuality.forRotation(6)(a, b), isNegative);
    expect(AttendanceQuality.fewestAfterLongest([4, 2], [4, 3]), isNegative);
  });
}
