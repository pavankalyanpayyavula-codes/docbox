// Tests for the PDF engine: merge, split, lock, watermark, page numbers, sign.
// (Compress needs a phone to draw pages, so it is covered by the
// integration test and the manual checklist instead.)

import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/pdf_tools.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'helpers.dart';

String allText(Uint8List bytes, {String? password}) {
  final d = PdfDocument(inputBytes: bytes, password: password);
  final text = PdfTextExtractor(d).extractText();
  d.dispose();
  return text;
}

void main() {
  late Uint8List three; // pages 200, 300, 400 points wide
  late Uint8List two; // pages 250, 350 points wide

  setUpAll(() async {
    three = await makePdf([200, 300, 400]);
    two = await makePdf([250, 350]);
  });

  group('pageCount / pageSizes', () {
    test('counts pages', () {
      expect(pageCount(three, 'three.pdf'), 3);
      expect(pageCount(two, 'two.pdf'), 2);
    });

    test('reads each page size', () {
      final sizes = pageSizes(three, 'three.pdf');
      expect(sizes.map((s) => s.width.round()), [200, 300, 400]);
      expect(sizes.every((s) => s.height.round() == 500), isTrue);
    });

    test('a broken file gives a friendly PdfOpenError with its name', () {
      final junk = Uint8List.fromList(List.filled(100, 7));
      expect(
        () => pageCount(junk, 'broken.pdf'),
        throwsA(isA<PdfOpenError>().having((e) => e.fileName, 'fileName', 'broken.pdf')),
      );
    });
  });

  group('mergePdfs', () {
    test('joins all pages in the chosen order', () {
      final out = mergePdfs([('two.pdf', two), ('three.pdf', three)]);
      expect(pageCount(out, 'out'), 5);
      expect(pageSizes(out, 'out').map((s) => s.width.round()), [250, 350, 200, 300, 400]);
    });

    test('keeps the text of every page', () {
      final text = allText(mergePdfs([('a', three), ('b', two)]));
      expect(text, matches(RegExp(r'Page\s+3')));
      expect(text, matches(RegExp(r'Page\s+2')));
    });

    test('names the broken file when one input is bad', () {
      final junk = Uint8List.fromList(List.filled(50, 1));
      expect(
        () => mergePdfs([('good.pdf', two), ('bad.pdf', junk)]),
        throwsA(isA<PdfOpenError>().having((e) => e.fileName, 'fileName', 'bad.pdf')),
      );
    });
  });

  group('extractPages (Split)', () {
    test('keeps only the chosen pages, in order', () {
      final out = extractPages(three, 'three.pdf', [2, 0]);
      expect(pageSizes(out, 'out').map((s) => s.width.round()), [400, 200]);
    });

    test('works with parsePageRanges output', () {
      final pages = parsePageRanges('2-3', 3)!;
      final out = extractPages(three, 'three.pdf', pages);
      expect(pageCount(out, 'out'), 2);
    });
  });

  group('lockPdf', () {
    test('cannot be opened without the password', () {
      final locked = lockPdf(three, 'three.pdf', 'secret1');
      expect(() => pageCount(locked, 'locked.pdf'), throwsA(isA<PdfOpenError>()));
    });

    test('opens with the right password and keeps all pages', () {
      final locked = lockPdf(three, 'three.pdf', 'secret1');
      final d = PdfDocument(inputBytes: locked, password: 'secret1');
      expect(d.pages.count, 3);
      d.dispose();
    });
  });

  group('unlockPdf', () {
    test('needsPassword is true only for locked PDFs', () {
      expect(needsPassword(three, 'three.pdf'), isFalse);
      expect(needsPassword(lockPdf(three, 'three.pdf', 'secret1'), 'locked.pdf'), isTrue);
    });

    test('needsPassword gives PdfOpenError for a broken file', () {
      final junk = Uint8List.fromList(List.filled(100, 7));
      expect(() => needsPassword(junk, 'broken.pdf'), throwsA(isA<PdfOpenError>()));
    });

    test('with the right password, the result opens without one', () {
      final locked = lockPdf(three, 'three.pdf', 'secret1');
      final out = unlockPdf(locked, 'locked.pdf', 'secret1');
      expect(needsPassword(out, 'out'), isFalse);
      expect(pageCount(out, 'out'), 3);
      expect(allText(out), matches(RegExp(r'Page\s+3')));
      expect(String.fromCharCodes(out).contains('/Encrypt'), isFalse, reason: 'should not be encrypted at all');
    });

    test('a wrong password gives WrongPasswordError', () {
      final locked = lockPdf(three, 'three.pdf', 'secret1');
      expect(() => unlockPdf(locked, 'locked.pdf', 'nope'), throwsA(isA<WrongPasswordError>()));
    });

    test('an unlocked PDF can be locked again', () {
      final out = unlockPdf(lockPdf(three, 'a', 'secret1'), 'a', 'secret1');
      final again = lockPdf(out, 'a', 'other22');
      expect(needsPassword(again, 'a'), isTrue);
      expect(pageCount(unlockPdf(again, 'a', 'other22'), 'b'), 3);
    });
  });

  group('addTextAndNumbers (Watermark)', () {
    test('adds "1 / 3" style page numbers', () {
      final out = addTextAndNumbers(three, 'three.pdf', pageNumbers: true);
      final text = allText(out);
      expect(text, contains('1 / 3'));
      expect(text, contains('3 / 3'));
    });

    test('adds a watermark and keeps the page count', () {
      final out = addTextAndNumbers(three, 'three.pdf', watermark: 'COPY');
      expect(pageCount(out, 'out'), 3);
      expect(allText(out), contains('COPY'));
    });

    test('blank watermark and no numbers leaves the text unchanged', () {
      final out = addTextAndNumbers(three, 'three.pdf', watermark: '   ');
      expect(allText(out), isNot(contains('/ 3')));
      expect(pageCount(out, 'out'), 3);
    });
  });

  group('stampSignature (Sign PDF)', () {
    test('adds the signature image only to the chosen page', () {
      final out = stampSignature(three, 'three.pdf', 2, signaturePng(), const Rect.fromLTWH(0.5, 0.8, 0.3, 0.1));
      expect(pageCount(out, 'out'), 3);
      expect(out.length, greaterThan(three.length));
      expect(pageSizes(out, 'out').map((s) => s.width.round()), [200, 300, 400]);
    });
  });

  group('CompressLevel', () {
    test('stronger levels use lower resolution and quality', () {
      expect(CompressLevel.light.dpi, greaterThan(CompressLevel.medium.dpi));
      expect(CompressLevel.medium.dpi, greaterThan(CompressLevel.strong.dpi));
      expect(CompressLevel.light.jpegQuality, greaterThan(CompressLevel.strong.jpegQuality));
    });
  });
}
