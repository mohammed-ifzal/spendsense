import 'package:finance_tracker/core/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('paiseFromText', () {
    test('parses whole and decimal rupees to paise', () {
      expect(paiseFromText('100'), 10000);
      expect(paiseFromText('12.5'), 1250);
      expect(paiseFromText('12.05'), 1205);
      expect(paiseFromText('0.01'), 1);
      expect(paiseFromText('.5'), 50);
      expect(paiseFromText('5.'), 500);
      expect(paiseFromText('  42  '), 4200);
      expect(paiseFromText('-12.34'), -1234);
    });

    test('rejects more than 2 decimals', () {
      expect(paiseFromText('1.234'), isNull);
      expect(paiseFromText('0.001'), isNull);
      expect(paiseFromText('10.500'), isNull);
    });

    test('accepts Western and Indian comma grouping', () {
      expect(paiseFromText('1,234.56'), 123456);
      expect(paiseFromText('1,234,567'), 123456700);
      expect(paiseFromText('1,23,456'), 12345600);
      expect(paiseFromText('12,34,567.89'), 123456789);
    });

    test('rejects "12,50" and other misplaced commas', () {
      for (final bad in ['12,50', '1,5', '1,00,00', ',500', '500,', '1,,000']) {
        expect(paiseFromText(bad), isNull, reason: bad);
      }
    });

    test('rejects non-numbers', () {
      for (final bad in ['', ' ', '.', '-', 'abc', '₹100', '1.2.3', '1e3']) {
        expect(paiseFromText(bad), isNull, reason: '"$bad"');
      }
    });
  });

  group('conversion and formatting', () {
    test('numeric(12,2) doubles convert exactly', () {
      expect(paiseFromDouble(0.29), 29);
      expect(paiseFromDouble(1.15), 115);
      expect(paiseFromDouble(9999999999.99), 999999999999);
      expect(rupeesFromPaise(123456), 1234.56);
    });

    test('textFromPaise', () {
      expect(textFromPaise(0), '0');
      expect(textFromPaise(10000), '100');
      expect(textFromPaise(1205), '12.05');
      expect(textFromPaise(-5), '-0.05');
    });

    test('paise survive round trips through text and double', () {
      for (var p = -100500; p <= 100500; p += 7) {
        expect(paiseFromText(textFromPaise(p)), p);
        expect(paiseFromDouble(rupeesFromPaise(p)), p);
      }
    });
  });

  group('evenSplitPaise', () {
    test('Rs 100 / 3 gives the extra paisa to the payer', () {
      expect(evenSplitPaise(10000, 3, 0), [3334, 3333, 3333]);
      expect(evenSplitPaise(10000, 3, 2), [3333, 3333, 3334]);
    });

    test('all remainder paise go to the payer', () {
      expect(evenSplitPaise(101, 3, 1), [33, 35, 33]);
      expect(evenSplitPaise(2, 3, 0), [2, 0, 0]);
    });

    test('shares always sum to the total exactly', () {
      for (var total = 0; total <= 500; total++) {
        for (var n = 1; n <= 7; n++) {
          final shares = evenSplitPaise(total, n, n - 1);
          expect(shares.length, n);
          expect(shares.fold<int>(0, (a, b) => a + b), total);
        }
      }
    });
  });
}
