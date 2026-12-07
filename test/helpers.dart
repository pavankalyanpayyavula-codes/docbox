// Shared test helpers: build small PDFs and images in memory, and a fake
// "phone storage" folder so file tests don't need a real device.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:pdf/pdf.dart' as pdfw;
import 'package:pdf/widgets.dart' as pw;
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// A PDF with one page per entry in [widths] (points). Each page says "Page N".
Future<Uint8List> makePdf(List<double> widths, {double height = 500}) async {
  final doc = pw.Document();
  for (var i = 0; i < widths.length; i++) {
    doc.addPage(pw.Page(
      pageFormat: pdfw.PdfPageFormat(widths[i], height),
      build: (_) => pw.Text('Page ${i + 1}'),
    ));
  }
  return doc.save();
}

/// A solid-colour JPEG.
Uint8List solidJpg(int w, int h, int r, int g, int b) {
  final im = img.Image(width: w, height: h);
  img.fill(im, color: img.ColorRgb8(r, g, b));
  return img.encodeJpg(im, quality: 95);
}

/// A small transparent PNG with a dark stroke, like a signature.
Uint8List signaturePng() {
  final im = img.Image(width: 60, height: 20, numChannels: 4);
  img.drawLine(im, x1: 2, y1: 15, x2: 58, y2: 4, color: img.ColorRgba8(20, 20, 20, 255), thickness: 2);
  return img.encodePng(im);
}

/// Points getApplicationDocumentsDirectory / getTemporaryDirectory at a temp folder.
class FakePathProvider extends Fake with MockPlatformInterfaceMixin implements PathProviderPlatform {
  FakePathProvider(this.root);
  final Directory root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root.path;

  @override
  Future<String?> getTemporaryPath() async => root.path;
}
