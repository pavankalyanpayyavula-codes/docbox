// Photo editor: crop, rotate, filters (Magic colour, Grayscale, B&W),
// brightness and contrast. Opened by tapping a page in Photos to PDF.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_cropper/image_cropper.dart';
import 'package:path_provider/path_provider.dart';

import 'common.dart';

enum EditFilter {
  original('Original'),
  magic('Magic colour'),
  gray('Grayscale'),
  bw('Black & white');

  const EditFilter(this.label);
  final String label;
}

// ---------- image work (runs in the background so the app stays smooth) ----------

Uint8List rotate90(Uint8List bytes) {
  final src = img.bakeOrientation(img.decodeImage(bytes)!);
  return img.encodeJpg(img.copyRotate(src, angle: 90), quality: 92);
}

Uint8List shrinkForPreview(Uint8List bytes) {
  var src = img.bakeOrientation(img.decodeImage(bytes)!);
  if (src.width > 900) src = img.copyResize(src, width: 900);
  return img.encodeJpg(src, quality: 85);
}

Uint8List renderEdit((Uint8List, int, double, double) job) {
  final (bytes, filterIndex, brightness, contrast) = job;
  final src = img.bakeOrientation(img.decodeImage(bytes)!);
  final f = EditFilter.values[filterIndex];
  var c = contrast;
  var b = brightness;
  if (f == EditFilter.magic) {
    c *= 1.35;
    b += 18;
  }
  final gray = f == EditFilter.gray || f == EditFilter.bw;
  double clamp(double v) => v < 0 ? 0 : (v > 255 ? 255 : v);
  for (final p in src) {
    var r = p.r.toDouble(), g = p.g.toDouble(), bl = p.b.toDouble();
    if (gray) {
      final l = 0.299 * r + 0.587 * g + 0.114 * bl;
      r = l;
      g = l;
      bl = l;
    }
    r = clamp((r - 128) * c + 128 + b);
    g = clamp((g - 128) * c + 128 + b);
    bl = clamp((bl - 128) * c + 128 + b);
    if (f == EditFilter.bw) {
      final v = r > 150 ? 255.0 : 0.0;
      r = v;
      g = v;
      bl = v;
    }
    p
      ..r = r
      ..g = g
      ..b = bl;
  }
  return img.encodeJpg(src, quality: 90);
}

/// Bakes a page's on-screen rotation into the image itself.
Future<Uint8List> applyQuarterTurns(Uint8List bytes, int turns) async {
  var out = bytes;
  for (var i = 0; i < turns % 4; i++) {
    out = await compute(rotate90, out);
  }
  return out;
}

// ---------- screen ----------

class ImageEditScreen extends StatefulWidget {
  const ImageEditScreen({super.key, required this.bytes});
  final Uint8List bytes;

  @override
  State<ImageEditScreen> createState() => _ImageEditScreenState();
}

class _ImageEditScreenState extends State<ImageEditScreen> {
  late Uint8List _base = widget.bytes; // full size, after crop/rotate
  Uint8List? _small; // small copy for fast preview
  Uint8List? _preview;
  EditFilter _filter = EditFilter.original;
  double _brightness = 0; // -60..60
  double _contrast = 1; // 0.6..1.6
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refreshSmall();
  }

  Future<void> _refreshSmall() async {
    _small = await compute(shrinkForPreview, _base);
    await _refreshPreview();
  }

  Future<void> _refreshPreview() async {
    final small = _small;
    if (small == null) return;
    final out = await compute(renderEdit, (small, _filter.index, _brightness, _contrast));
    if (mounted) setState(() => _preview = out);
  }

  Future<void> _crop() async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/crop_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await file.writeAsBytes(_base);
    final cropped = await ImageCropper().cropImage(
      sourcePath: file.path,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Crop',
          toolbarColor: brandColor,
          toolbarWidgetColor: Colors.white,
          activeControlsWidgetColor: brandColor,
          lockAspectRatio: false,
        ),
      ],
    );
    if (cropped == null) return;
    _base = await cropped.readAsBytes();
    await _refreshSmall();
  }

  Future<void> _rotate() async {
    setState(() => _busy = true);
    _base = await compute(rotate90, _base);
    await _refreshSmall();
    if (mounted) setState(() => _busy = false);
  }

  void _reset() {
    setState(() {
      _filter = EditFilter.original;
      _brightness = 0;
      _contrast = 1;
      _base = widget.bytes;
    });
    _refreshSmall();
  }

  Future<void> _done() async {
    setState(() => _busy = true);
    final unchanged = _filter == EditFilter.original && _brightness == 0 && _contrast == 1;
    final out = unchanged ? _base : await compute(renderEdit, (_base, _filter.index, _brightness, _contrast));
    if (mounted) Navigator.pop(context, out);
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit photo', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          TextButton(onPressed: _busy ? null : _reset, child: const Text('Reset')),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: Container(
            width: double.infinity,
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            padding: const EdgeInsets.all(16),
            child: preview == null
                ? const Center(child: CircularProgressIndicator())
                : Image.memory(preview, fit: BoxFit.contain, gaplessPlayback: true),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _crop,
                icon: const Icon(Icons.crop),
                label: const Text('Crop'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _rotate,
                icon: const Icon(Icons.rotate_right),
                label: const Text('Rotate'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              ),
            ),
          ]),
        ),
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final f in EditFilter.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f.label),
                    selected: _filter == f,
                    onSelected: (_) {
                      setState(() => _filter = f);
                      _refreshPreview();
                    },
                  ),
                ),
            ],
          ),
        ),
        _slider(Icons.brightness_6_outlined, 'Brightness', _brightness, -60, 60, (v) => _brightness = v),
        _slider(Icons.contrast, 'Contrast', _contrast, 0.6, 1.6, (v) => _contrast = v),
      ]),
      bottomNavigationBar: ToolScaffoldBottom(
        action: BigButton(label: 'Done', icon: Icons.check, busy: _busy, onPressed: _done),
      ),
    );
  }

  Widget _slider(IconData icon, String label, double value, double min, double max, void Function(double) set) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(children: [
        Icon(icon, size: 22),
        const SizedBox(width: 8),
        SizedBox(width: 82, child: Text(label)),
        Expanded(
          child: Slider(
            value: value,
            min: min,
            max: max,
            onChanged: (v) => setState(() => set(v)),
            onChangeEnd: (_) => _refreshPreview(),
          ),
        ),
      ]),
    );
  }
}
