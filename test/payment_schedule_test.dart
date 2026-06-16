import 'package:flutter_test/flutter_test.dart';
import 'package:obligations_manager/app_database.dart';

void main() {
  test('moves weekend payment to next business day', () {
    final adjusted = nextBusinessDay(DateTime(2026, 6, 14), {});

    expect(adjusted, DateTime(2026, 6, 15));
  });

  test('moves holiday payment to next business day', () {
    final adjusted = nextBusinessDay(DateTime(2026, 5, 26), {'2026-05-26'});

    expect(adjusted, DateTime(2026, 5, 27));
  });

  test('uses month end when requested day does not exist', () {
    expect(clampPaymentDay(2027, 2, 31), 28);
    expect(clampPaymentDay(2028, 2, 31), 29);
  });
}
