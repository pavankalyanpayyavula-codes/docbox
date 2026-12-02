// Sign PDF: draw a signature once (it's remembered), then drag and
// resize it onto any page.

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';

import 'common.dart';
import 'pdf_tools.dart';

Future<File> _signatureFile() async {
  final docs = await getApplicationDocumentsDirectory();
  return File('${docs.path}/signature.png');
}

// ================= signature pad =================

class SignaturePadScreen extends StatefulWidget {
  const SignaturePadScreen({super.key});
  @override
  State<SignaturePadScreen> createState() => _SignaturePadScreenState();
}

class _SignaturePadScreenState extends State<SignaturePadScreen> {
  final List<List<Offset>> _strokes = [];
  Color _ink = const Color(0xFF1A1A1A);

  Future<void> _done() async {
    if (_strokes.isEmpty) return;
    // Find the area that was drawn on, plus a little padding.
    var minX = double.infinity, minY = double.infinity, maxX = -double.infinity, maxY = -double.infinity;
    for (final s in _strokes) {
      for (final p in s) {
        if (p.dx < minX) minX = p.dx;
        if (p.dy < minY) minY = p.dy;
        if (p.dx > maxX) maxX = p.dx;
        if (p.dy > maxY) maxY = p.dy;
      }
    }
    const pad = 8.0, scale = 3.0; // draw 3x bigger for sharpness
    final w = (maxX - minX + pad * 2), h = (maxY - minY + pad * 2);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(scale);
    canvas.translate(-minX + pad, -minY + pad);
    _paintStrokes(canvas, _strokes, _ink);
    final image = await recorder.endRecording().toImage((w * scale).ceil(), (h * scale).ceil());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null || !mounted) return;
    final png = data.buffer.asUint8List();
    await (await _signatureFile()).writeAsBytes(png, flush: true);
    if (mounted) Navigator.pop(context, png);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Draw your signature', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [TextButton(onPressed: () => setState(_strokes.clear), child: const Text('Clear'))],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.black26),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: GestureDetector(
                  onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
                  onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
                  child: CustomPaint(
                    painter: _PadPainter(_strokes, _ink),
                    child: _strokes.isEmpty
                        ? const Center(
                            child: Text('Sign here with your finger',
                                style: TextStyle(color: Colors.black45, fontSize: 18)))
                        : const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Text('Ink: '),
            for (final c in const [Color(0xFF1A1A1A), Color(0xFF1F3FBF)])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: InkResponse(
                  onTap: () => setState(() => _ink = c),
                  radius: 26,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      border: Border.all(color: _ink == c ? brandColor : Colors.transparent, width: 3),
                    ),
                  ),
                ),
              ),
          ]),
        ]),
      ),
      bottomNavigationBar: ToolScaffoldBottom(
        action: BigButton(label: 'Use this signature', icon: Icons.check, onPressed: _strokes.isEmpty ? null : _done),
      ),
    );
  }
}

void _paintStrokes(Canvas canvas, List<List<Offset>> strokes, Color ink) {
  final paint = Paint()
    ..color = ink
    ..strokeWidth = 3.2
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  for (final s in strokes) {
    if (s.length == 1) {
      canvas.drawCircle(s.first, 1.6, paint..style = PaintingStyle.fill);
      paint.style = PaintingStyle.stroke;
      continue;
    }
    final path = Path()..moveTo(s.first.dx, s.first.dy);
    for (final p in s.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, paint);
  }
}

class _PadPainter extends CustomPainter {
  _PadPainter(this.strokes, this.ink);
  final List<List<Offset>> strokes;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) => _paintStrokes(canvas, strokes, ink);
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

// ================= Sign PDF =================

class SignPdfScreen extends StatefulWidget {
  const SignPdfScreen({super.key});
  @override
  State<SignPdfScreen> createState() => _SignPdfScreenState();
}

class _SignPdfScreenState extends State<SignPdfScreen> {
  PickedPdf? _file;
  List<Size> _sizes = [];
  int _page = 0;
  Uint8List? _pageImage;
  Uint8List? _signature;
  double _sigAspect = 0.4; // height / width
  Offset _pos = const Offset(0.55, 0.78); // top-left, as a fraction of the page
  double _width = 0.32; // fraction of page width
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final f = await _signatureFile();
    if (await f.exists()) _setSignature(await f.readAsBytes());
  }

  void _setSignature(Uint8List png) {
    final decoded = img.decodePng(png);
    setState(() {
      _signature = png;
      if (decoded != null) _sigAspect = decoded.height / decoded.width;
    });
  }

  Future<void> _pick() async {
    final picked = await pickPdfs();
    if (picked.isEmpty) return;
    try {
      final sizes = pageSizes(picked.first.bytes, picked.first.name);
      setState(() {
        _file = picked.first;
        _sizes = sizes;
        _page = sizes.length - 1; // signatures usually go on the last page
      });
      await _renderPage();
    } catch (_) {
      if (mounted) showSnack(context, 'This PDF could not be opened. It may be locked or damaged.');
    }
  }

  Future<void> _renderPage() async {
    final f = _file;
    if (f == null) return;
    setState(() => _pageImage = null);
    await for (final r in Printing.raster(f.bytes, pages: [_page], dpi: 96)) {
      final png = await r.toPng();
      if (mounted) setState(() => _pageImage = png);
    }
  }

  Future<void> _drawSignature() async {
    final png = await Navigator.of(context).push<Uint8List>(
      MaterialPageRoute(builder: (_) => const SignaturePadScreen()),
    );
    if (png != null) _setSignature(png);
  }

  Future<void> _apply() async {
    final f = _file!, sig = _signature!;
    final pageSize = _sizes[_page];
    final heightFrac = _width * _sigAspect * pageSize.width / pageSize.height;
    setState(() => _busy = true);
    await Future.delayed(const Duration(milliseconds: 50));
    try {
      final out = stampSignature(f.bytes, f.name, _page, sig, Rect.fromLTWH(_pos.dx, _pos.dy, _width, heightFrac));
      if (!mounted) return;
      setState(() => _busy = false);
      deliverPdf(context, out, '${baseName(f.name)}_signed');
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, 'Could not sign this PDF. Please try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _file;
    return ToolScaffold(
      title: 'Sign PDF',
      action: f == null
          ? null
          : _signature == null
              ? BigButton(label: 'Draw your signature', icon: Icons.draw_outlined, onPressed: _drawSignature)
              : BigButton(label: 'Sign & save', icon: Icons.check, busy: _busy, onPressed: _apply),
      body: f == null
          ? EmptyPrompt(
              icon: Icons.draw_outlined,
              text: 'Sign a PDF on your phone',
              note: 'Draw your signature once. We\'ll remember it for next time.',
              buttonLabel: 'Choose a PDF',
              onPressed: _pick,
            )
          : Column(children: [
              if (_sizes.length > 1)
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  IconButton(
                    tooltip: 'Previous page',
                    onPressed: _page == 0 ? null : () { setState(() => _page--); _renderPage(); },
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('Page ${_page + 1} of ${_sizes.length}', style: const TextStyle(fontSize: 16)),
                  IconButton(
                    tooltip: 'Next page',
                    onPressed: _page == _sizes.length - 1 ? null : () { setState(() => _page++); _renderPage(); },
                    icon: const Icon(Icons.chevron_right),
                  ),
                ]),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: _sizes[_page].width / _sizes[_page].height,
                      child: LayoutBuilder(builder: (context, box) {
                        final w = box.maxWidth, h = box.maxHeight;
                        final sigW = _width * w, sigH = sigW * _sigAspect;
                        return Container(
                          decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(blurRadius: 6, color: Colors.black26)]),
                          child: Stack(children: [
                            if (_pageImage != null)
                              Positioned.fill(child: Image.memory(_pageImage!, fit: BoxFit.fill, gaplessPlayback: true))
                            else
                              const Center(child: CircularProgressIndicator()),
                            if (_signature != null)
                              Positioned(
                                left: _pos.dx * w,
                                top: _pos.dy * h,
                                width: sigW,
                                height: sigH,
                                child: GestureDetector(
                                  onPanUpdate: (d) => setState(() {
                                    _pos = Offset(
                                      (_pos.dx + d.delta.dx / w).clamp(0.0, 1 - sigW / w),
                                      (_pos.dy + d.delta.dy / h).clamp(0.0, 1 - sigH / h),
                                    );
                                  }),
                                  child: Container(
                                    decoration: BoxDecoration(border: Border.all(color: brandColor, width: 1.5)),
                                    child: Image.memory(_signature!, fit: BoxFit.contain),
                                  ),
                                ),
                              ),
                          ]),
                        );
                      }),
                    ),
                  ),
                ),
              ),
              if (_signature != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    const Icon(Icons.open_in_full, size: 20),
                    const SizedBox(width: 8),
                    const Text('Size'),
                    Expanded(
                      child: Slider(
                        value: _width,
                        min: 0.12,
                        max: 0.7,
                        onChanged: (v) => setState(() {
                          _width = v;
                          _pos = Offset(_pos.dx.clamp(0.0, 1 - v), _pos.dy);
                        }),
                      ),
                    ),
                    TextButton(onPressed: _drawSignature, child: const Text('Redraw')),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(_signature == null ? '' : 'Drag the signature to where it should go',
                    style: TextStyle(color: Theme.of(context).hintColor)),
              ),
            ]),
    );
  }
}
