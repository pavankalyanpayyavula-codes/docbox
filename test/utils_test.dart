import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/common.dart';
import 'package:pdf_maker/pdf_tools.dart';

void main() {
  group('parsePageRanges', () {
    test('single pages and ranges, in the order typed', () {
      expect(parsePageRanges('1-3, 5', 10), [0, 1, 2, 4]);
      expect(parsePageRanges('7', 10), [6]);
    });

    test('a backwards range gives pages in reverse', () {
      expect(parsePageRanges('3-1', 5), [2, 1, 0]);
    });

    test('spaces and extra commas are fine', () {
      expect(parsePageRanges('  2 ,, 4  ', 5), [1, 3]);
      expect(parsePageRanges('1 3', 5), [0, 2]);
    });

    test('rejects empty, zero, out-of-range and junk', () {
      expect(parsePageRanges('', 5), isNull);
      expect(parsePageRanges('   ', 5), isNull);
      expect(parsePageRanges('0', 5), isNull);
      expect(parsePageRanges('6', 5), isNull);
      expect(parsePageRanges('2-9', 5), isNull);
      expect(parsePageRanges('abc', 5), isNull);
      expect(parsePageRanges('3-', 5), isNull);
      expect(parsePageRanges('-2', 5), isNull);
    });
  });

  group('cleanFileName', () {
    test('removes characters Android does not allow', () {
      expect(cleanFileName('my/doc?:*"<>|\\', 'x'), 'mydoc');
    });
    test('trims spaces', () {
      expect(cleanFileName('  Bill Nov  ', 'x'), 'Bill Nov');
    });
    test('falls back when empty', () {
      expect(cleanFileName('', 'Scan'), 'Scan');
      expect(cleanFileName('///', 'Scan'), 'Scan');
    });
    test('keeps Hindi and other languages', () {
      expect(cleanFileName('बिल नवंबर', 'x'), 'बिल नवंबर');
    });
    test('limits length to 80 characters', () {
      expect(cleanFileName('a' * 120, 'x').length, 80);
    });
  });

  group('baseName', () {
    test('strips .pdf in any case', () {
      expect(baseName('report.pdf'), 'report');
      expect(baseName('REPORT.PDF'), 'REPORT');
    });
    test('leaves other names alone', () {
      expect(baseName('report'), 'report');
      expect(baseName('photo.jpg'), 'photo.jpg');
    });
  });

  group('formatBytes', () {
    test('bytes, KB and MB', () {
      expect(formatBytes(500), '500 B');
      expect(formatBytes(2048), '2 KB');
      expect(formatBytes((2.5 * 1024 * 1024).round()), '2.5 MB');
    });
  });

  test('timestampName looks like Prefix_YYYYMMDD_HHMM.pdf', () {
    expect(timestampName('Scan'), matches(RegExp(r'^Scan_\d{8}_\d{4}\.pdf$')));
  });
}
