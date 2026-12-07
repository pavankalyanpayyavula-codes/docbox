import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'common.dart';
import 'edit_image.dart';

/// Photos (or scanned pages) → PDF. Reorder by dragging, rotate, delete.
class ImagesToPdfScreen extends StatefulWidget {
  const ImagesToPdfScreen({super.key, this.initial = const [], this.title = 'Photos to PDF', this.filePrefix = 'PDF'});
  final List<PickedImage> initial;
  final String title;
  final String filePrefix;

  @override
  State<ImagesToPdfScreen> createState() => _ImagesToPdfScreenState();
}

class _ImagesToPdfScreenState extends State<ImagesToPdfScreen> {
  late final List<PickedImage> _images = [...widget.initial];
  final ImagePicker _picker = ImagePicker();
  bool _busy = false;
  String _pageSize = 'A4';
  bool _margin = true;
  bool _numbers = false;

  Future<void> _pickFromGallery() async {
    final files = await _picker.pickMultiImage(maxWidth: 2400, imageQuality: 85);
    for (final f in files) {
      _images.add(PickedImage(await f.readAsBytes()));
    }
    if (mounted) setState(() {});
  }

  Future<void> _pickFromCamera() async {
    final f = await _picker.pickImage(source: ImageSource.camera, maxWidth: 2400, imageQuality: 85);
    if (f == null) return;
    _images.add(PickedImage(await f.readAsBytes()));
    if (mounted) setState(() {});
  }

  void _showAddSheet() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Gallery'),
            onTap: () {
              Navigator.pop(ctx);
              _pickFromGallery();
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Camera'),
            onTap: () {
              Navigator.pop(ctx);
              _pickFromCamera();
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _edit(PickedImage im) async {
    final start = await applyQuarterTurns(im.bytes, im.quarterTurns);
    if (!mounted) return;
    final out = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(builder: (_) => ImageEditScreen(bytes: start)),
    );
    if (out == null || !mounted) return;
    final i = _images.indexOf(im);
    if (i < 0) return;
    setState(() => _images[i] = PickedImage(out));
  }

  Future<void> _createPdf() async {
    if (_images.isEmpty) return;
    setState(() => _busy = true);
    try {
      final format = _pageSize == 'A4' ? PdfPageFormat.a4 : PdfPageFormat.letter;
      final doc = pw.Document();
      final total = _images.length;
      for (var i = 0; i < total; i++) {
        final im = _images[i];
        final pic = pw.Image(pw.MemoryImage(im.bytes), fit: pw.BoxFit.contain);
        final body = pw.Center(
          child: im.quarterTurns == 0
              ? pic
              : pw.Transform.rotateBox(angle: -im.quarterTurns * math.pi / 2, child: pic),
        );
        doc.addPage(pw.Page(
          pageFormat: format,
          margin: pw.EdgeInsets.all(_margin ? 24 : 0),
          build: (_) => !_numbers
              ? body
              : pw.Column(children: [
                  pw.Expanded(child: body),
                  pw.SizedBox(height: 6),
                  pw.Text('${i + 1} / $total', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                ]),
        ));
      }
      final bytes = await doc.save();
      if (!mounted) return;
      setState(() => _busy = false);
      deliverPdf(context, bytes, timestampName(widget.filePrefix));
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, 'Could not create the PDF. Please try again.');
    }
  }

  void _showOptions() {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Page size', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'A4', label: Text('A4')),
                  ButtonSegment(value: 'Letter', label: Text('Letter')),
                ],
                selected: {_pageSize},
                onSelectionChanged: (s) {
                  setState(() => _pageSize = s.first);
                  setSheet(() {});
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('White margin around photos'),
                value: _margin,
                onChanged: (v) {
                  setState(() => _margin = v);
                  setSheet(() {});
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Page numbers'),
                value: _numbers,
                onChanged: (v) {
                  setState(() => _numbers = v);
                  setSheet(() {});
                },
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final n = _images.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [IconButton(tooltip: 'Options', icon: const Icon(Icons.tune), onPressed: _showOptions)],
      ),
      body: n == 0 ? _empty() : _list(),
      floatingActionButton: n == 0
          ? null
          : FloatingActionButton(onPressed: _showAddSheet, tooltip: 'Add photos', child: const Icon(Icons.add)),
      bottomNavigationBar: _bottom(n),
    );
  }

  Widget _bottom(int n) {
    return ToolScaffoldBottom(
      action: n == 0
          ? null
          : BigButton(
              label: 'Create PDF · $n page${n > 1 ? 's' : ''}',
              icon: Icons.picture_as_pdf,
              busy: _busy,
              onPressed: _createPdf,
            ),
    );
  }

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.add_photo_alternate_outlined, size: 88, color: brandColor),
          const SizedBox(height: 16),
          const Text('Turn photos into a PDF',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
          const SizedBox(height: 24),
          BigButton(label: 'Choose photos', icon: Icons.photo_library_outlined, onPressed: _pickFromGallery),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: OutlinedButton.icon(
              onPressed: _pickFromCamera,
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Take a photo', style: TextStyle(fontSize: 17)),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _list() {
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
      itemCount: _images.length,
      onReorder: (oldIndex, newIndex) {
        setState(() {
          if (newIndex > oldIndex) newIndex -= 1;
          _images.insert(newIndex, _images.removeAt(oldIndex));
        });
      },
      itemBuilder: (context, i) {
        final im = _images[i];
        return Card(
          key: ObjectKey(im),
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(children: [
              GestureDetector(
                onTap: () => _edit(im),
                child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Container(
                  width: 64,
                  height: 84,
                  color: Colors.white,
                  child: RotatedBox(
                    quarterTurns: im.quarterTurns,
                    child: Image.memory(im.bytes, fit: BoxFit.contain, cacheWidth: 200),
                  ),
                ),
              ),
              ),
              const SizedBox(width: 14),
              Expanded(child: Text('Page ${i + 1}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
              IconButton(
                tooltip: 'Edit (crop, filters)',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _edit(im),
              ),
              IconButton(
                tooltip: 'Rotate',
                icon: const Icon(Icons.rotate_right),
                onPressed: () => setState(() => im.quarterTurns = (im.quarterTurns + 1) % 4),
              ),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() => _images.removeAt(i)),
              ),
              const SizedBox(width: 28), // room for the drag handle
            ]),
          ),
        );
      },
    );
  }
}
