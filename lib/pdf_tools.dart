// The PDF "engine": merge, split, lock and compress.
// Merge/split/lock use Syncfusion's free PDF library (Community License).
// Compress re-draws each page as a smaller JPEG image.

import 'dart:typed_data';
import 'dart:ui' show Offset, Rect, Size;

import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' as pdfw;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

/// Thrown when a PDF can't be opened (damaged or already password-locked).
class PdfOpenError implements Exception {
  const PdfOpenError(this.fileName);
  final String fileName;
}

PdfDocument _open(Uint8List bytes, String name) {
  try {
    return PdfDocument(inputBytes: bytes);
  } catch (_) {
    throw PdfOpenError(name);
  }
}

void _copyPage(PdfDocument out, PdfPage page) {
  final size = page.size;
  final section = out.sections!.add();
  section.pageSettings.size = size;
  section.pageSettings.margins.all = 0;
  final newPage = section.pages.add();
  newPage.graphics.drawPdfTemplate(page.createTemplate(), Offset.zero, size);
}

Uint8List _saveAndClose(PdfDocument doc) {
  final bytes = Uint8List.fromList(doc.saveSync());
  doc.dispose();
  return bytes;
}

int pageCount(Uint8List bytes, String name) {
  final d = _open(bytes, name);
  final n = d.pages.count;
  d.dispose();
  return n;
}

/// Joins PDFs in the given order. [files] is a list of (name, bytes).
Uint8List mergePdfs(List<(String, Uint8List)> files) {
  final out = PdfDocument();
  for (final (name, bytes) in files) {
    final src = _open(bytes, name);
    for (var i = 0; i < src.pages.count; i++) {
      _copyPage(out, src.pages[i]);
    }
    src.dispose();
  }
  return _saveAndClose(out);
}

/// Makes a new PDF with only the chosen pages (0-based indexes, in order).
Uint8List extractPages(Uint8List bytes, String name, List<int> pages) {
  final src = _open(bytes, name);
  final out = PdfDocument();
  for (final i in pages) {
    _copyPage(out, src.pages[i]);
  }
  src.dispose();
  return _saveAndClose(out);
}

/// Turns "1-3, 5, 8-6" into 0-based page indexes. Returns null if invalid.
List<int>? parsePageRanges(String text, int count) {
  final result = <int>[];
  final parts = text.split(RegExp(r'[,\s]+')).where((p) => p.isNotEmpty);
  if (parts.isEmpty) return null;
  for (final part in parts) {
    final m = RegExp(r'^(\d+)(?:-(\d+))?$').firstMatch(part);
    if (m == null) return null;
    final a = int.parse(m.group(1)!);
    final b = m.group(2) == null ? a : int.parse(m.group(2)!);
    if (a < 1 || b < 1 || a > count || b > count) return null;
    final step = a <= b ? 1 : -1;
    for (var p = a; p != b + step; p += step) {
      result.add(p - 1);
    }
  }
  return result;
}

/// Locks a PDF with a password (AES-256 encryption).
Uint8List lockPdf(Uint8List bytes, String name, String password) {
  final d = _open(bytes, name);
  d.security.algorithm = PdfEncryptionAlgorithm.aesx256Bit;
  d.security.userPassword = password;
  d.security.ownerPassword = password;
  return _saveAndClose(d);
}

/// Thrown by [unlockPdf] when the password is wrong.
class WrongPasswordError implements Exception {
  const WrongPasswordError();
}

bool _isPasswordError(Object e) => e.toString().toLowerCase().contains('password');

/// True if the PDF needs a password to open. Throws [PdfOpenError] if the
/// file is damaged or not a PDF.
bool needsPassword(Uint8List bytes, String name) {
  try {
    PdfDocument(inputBytes: bytes).dispose();
    return false;
  } catch (e) {
    if (_isPasswordError(e)) return true;
    throw PdfOpenError(name);
  }
}

/// Removes the password from a PDF, using the password the user knows.
/// Throws [WrongPasswordError] if it's wrong, [PdfOpenError] if damaged.
Uint8List unlockPdf(Uint8List bytes, String name, String password) {
  final PdfDocument d;
  try {
    d = PdfDocument(inputBytes: bytes, password: password);
  } catch (e) {
    if (_isPasswordError(e)) throw const WrongPasswordError();
    throw PdfOpenError(name);
  }
  d.security.userPassword = '';
  d.security.ownerPassword = '';
  return _saveAndClose(d);
}

/// Size of each page in points (1/72 inch).
List<Size> pageSizes(Uint8List bytes, String name) {
  final d = _open(bytes, name);
  final sizes = [for (var i = 0; i < d.pages.count; i++) d.pages[i].getClientSize()];
  d.dispose();
  return sizes;
}

/// Draws a signature image on one page. [box] is a fraction of the page
/// (0..1 for left, top, width, height), measured from the top-left corner.
Uint8List stampSignature(Uint8List bytes, String name, int pageIndex, Uint8List signaturePng, Rect box) {
  final d = _open(bytes, name);
  final page = d.pages[pageIndex];
  final s = page.getClientSize();
  page.graphics.drawImage(
    PdfBitmap(signaturePng),
    Rect.fromLTWH(box.left * s.width, box.top * s.height, box.width * s.width, box.height * s.height),
  );
  return _saveAndClose(d);
}

/// Adds a light diagonal watermark and/or "1 / 10" page numbers to every page.
/// The built-in font supports English letters, numbers and common symbols.
Uint8List addTextAndNumbers(Uint8List bytes, String name,
    {String watermark = '', bool pageNumbers = false, PdfColor? color}) {
  final d = _open(bytes, name);
  final n = d.pages.count;
  final numFont = PdfStandardFont(PdfFontFamily.helvetica, 11);
  final wmColor = color ?? PdfColor(19, 122, 80);
  for (var i = 0; i < n; i++) {
    final page = d.pages[i];
    final s = page.getClientSize();
    final g = page.graphics;
    if (watermark.trim().isNotEmpty) {
      final text = watermark.trim();
      final size = (s.width * 1.1 / (text.length * 0.6 + 1)).clamp(24.0, 110.0);
      final font = PdfStandardFont(PdfFontFamily.helvetica, size, style: PdfFontStyle.bold);
      final ts = font.measureString(text);
      g.save();
      g.setTransparency(0.18);
      g.translateTransform(s.width / 2, s.height / 2);
      g.rotateTransform(-45);
      g.drawString(text, font,
          brush: PdfSolidBrush(wmColor),
          bounds: Rect.fromLTWH(-ts.width / 2, -ts.height / 2, ts.width, ts.height));
      g.restore();
    }
    if (pageNumbers) {
      g.drawString('${i + 1} / $n', numFont,
          brush: PdfSolidBrush(PdfColor(90, 90, 90)),
          bounds: Rect.fromLTWH(0, s.height - 30, s.width, 18),
          format: PdfStringFormat(alignment: PdfTextAlignment.center));
    }
  }
  return _saveAndClose(d);
}

enum CompressLevel {
  light('Light', 'Best quality', 150, 75),
  medium('Medium', 'Good balance', 110, 60),
  strong('Strong', 'Smallest file', 80, 45);

  const CompressLevel(this.label, this.hint, this.dpi, this.jpegQuality);
  final String label;
  final String hint;
  final double dpi;
  final int jpegQuality;
}

/// Shrinks a PDF by re-drawing every page as a JPEG.
/// Works best on scanned documents and photo PDFs.
/// Note: text in the result can't be selected or searched.
Future<Uint8List> compressPdf(Uint8List bytes, CompressLevel level,
    {void Function(int done)? onPage}) async {
  final doc = pw.Document();
  var done = 0;
  await for (final page in Printing.raster(bytes, dpi: level.dpi)) {
    final rgba = page.pixels;
    final image = img.Image.fromBytes(
      width: page.width,
      height: page.height,
      bytes: rgba.buffer,
      bytesOffset: rgba.offsetInBytes,
      numChannels: 4,
    );
    // Put the page on white so transparent areas don't turn black.
    final white = img.Image(width: page.width, height: page.height);
    img.fill(white, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(white, image);
    final jpg = img.encodeJpg(white, quality: level.jpegQuality);

    final widthPt = page.width * 72 / level.dpi;
    final heightPt = page.height * 72 / level.dpi;
    doc.addPage(pw.Page(
      pageFormat: pdfw.PdfPageFormat(widthPt, heightPt),
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Image(pw.MemoryImage(jpg), fit: pw.BoxFit.fill),
    ));
    done++;
    onPage?.call(done);
  }
  return doc.save();
}
