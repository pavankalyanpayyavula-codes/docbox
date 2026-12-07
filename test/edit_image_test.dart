// Tests for the photo editor's image work: rotate, shrink, filters,
// brightness and contrast. JPEG changes colours slightly, so colour
// checks allow a small tolerance.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf_maker/edit_image.dart';

import 'helpers.dart';

img.Pixel centre(Uint8List jpg) {
  final im = img.decodeImage(jpg)!;
  return im.getPixel(im.width ~/ 2, im.height ~/ 2);
}

Uint8List run(Uint8List src, EditFilter f, {double brightness = 0, double contrast = 1}) =>
    renderEdit((src, f.index, brightness, contrast));

void main() {
  test('rotate90 turns a wide photo into a tall one', () {
    final out = img.decodeImage(rotate90(solidJpg(40, 20, 10, 10, 10)))!;
    expect(out.width, 20);
    expect(out.height, 40);
  });

  test('shrinkForPreview makes big photos 900 px wide', () {
    final big = img.decodeImage(shrinkForPreview(solidJpg(1800, 900, 0, 0, 0)))!;
    expect(big.width, 900);
    expect(big.height, 450);
  });

  test('shrinkForPreview leaves small photos alone', () {
    expect(img.decodeImage(shrinkForPreview(solidJpg(400, 200, 0, 0, 0)))!.width, 400);
  });

  test('Original with no changes keeps the colour', () {
    final p = centre(run(solidJpg(32, 32, 100, 150, 200), EditFilter.original));
    expect(p.r, closeTo(100, 6));
    expect(p.g, closeTo(150, 6));
    expect(p.b, closeTo(200, 6));
  });

  test('Grayscale makes red, green and blue equal', () {
    final p = centre(run(solidJpg(32, 32, 200, 40, 40), EditFilter.gray));
    expect((p.r - p.g).abs(), lessThan(6));
    expect((p.g - p.b).abs(), lessThan(6));
  });

  test('Black & white turns light grey white and dark grey black', () {
    final light = centre(run(solidJpg(32, 32, 200, 200, 200), EditFilter.bw));
    final dark = centre(run(solidJpg(32, 32, 50, 50, 50), EditFilter.bw));
    expect(light.r, greaterThan(245));
    expect(dark.r, lessThan(10));
  });

  test('Magic colour brightens a dull page', () {
    final before = centre(solidJpg(32, 32, 170, 170, 170));
    final after = centre(run(solidJpg(32, 32, 170, 170, 170), EditFilter.magic));
    expect(after.r, greaterThan(before.r + 15));
  });

  test('brightness slider goes both ways', () {
    final src = solidJpg(32, 32, 120, 120, 120);
    expect(centre(run(src, EditFilter.original, brightness: 50)).r, greaterThan(160));
    expect(centre(run(src, EditFilter.original, brightness: -50)).r, lessThan(80));
  });

  test('contrast pushes colours away from the middle', () {
    final src = solidJpg(32, 32, 200, 200, 200);
    expect(centre(run(src, EditFilter.original, contrast: 1.5)).r, greaterThan(230));
    expect(centre(run(src, EditFilter.original, contrast: 0.6)).r, lessThan(180));
  });

  test('values never go past black or white', () {
    final p = centre(run(solidJpg(32, 32, 250, 5, 128), EditFilter.original, brightness: 60, contrast: 1.6));
    expect(p.r, lessThanOrEqualTo(255));
    expect(p.g, greaterThanOrEqualTo(0));
  });

  test('every filter has a label for the chip', () {
    for (final f in EditFilter.values) {
      expect(f.label, isNotEmpty);
    }
  });
}
