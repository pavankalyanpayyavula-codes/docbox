import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'ads.dart';
import 'storage.dart';

const Color brandColor = Color(0xFF137A50);

class PickedImage {
  PickedImage(this.bytes);
  final Uint8List bytes;
  int quarterTurns = 0; // 0..3, each = 90° clockwise
}

class PickedPdf {
  PickedPdf(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Lets the user choose PDF files from their phone.
Future<List<PickedPdf>> pickPdfs({bool multiple = false}) async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['pdf'],
    allowMultiple: multiple,
    withData: true,
  );
  if (result == null) return [];
  return [
    for (final f in result.files)
      if (f.bytes != null) PickedPdf(f.name, f.bytes!),
  ];
}

/// The finish step for every tool:
/// 1. preview the finished PDF (Save or Back), 2. ask for a file name,
/// 3. save it to Documents/DocBox (shown in My files), 4. show a full-screen
/// ad (if due), 5. open the share sheet (WhatsApp, email, Drive, etc.).
Future<void> deliverPdf(BuildContext context, Uint8List bytes, String defaultName) async {
  final save = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => ResultPreviewScreen(bytes: bytes)),
  );
  if (save != true || !context.mounted) return; // went back to change something
  final name = await askFileName(context, baseName(defaultName));
  if (name == null) return; // cancelled
  var store = await pdfStore();
  PdfEntry entry;
  try {
    entry = await store.save(bytes, name);
  } catch (_) {
    // Phone storage refused: keep it inside the app instead.
    store = await privateStore();
    entry = await store.save(bytes, name);
  }
  if (context.mounted) showSnack(context, 'Saved to ${store.locationLabel}');
  Ads.instance.showInterstitialThen(() {
    Printing.sharePdf(bytes: bytes, filename: entry.name);
  });
}

Future<String?> askFileName(BuildContext context, String suggested,
    {String title = 'Name your PDF', String action = 'Save'}) {
  final controller = TextEditingController(text: suggested);
  controller.selection = TextSelection(baseOffset: 0, extentOffset: suggested.length);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        style: const TextStyle(fontSize: 18),
        decoration: const InputDecoration(suffixText: '.pdf', border: OutlineInputBorder()),
        onSubmitted: (v) => Navigator.pop(ctx, cleanFileName(v, suggested)),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: brandColor),
          onPressed: () => Navigator.pop(ctx, cleanFileName(controller.text, suggested)),
          child: Text(action),
        ),
      ],
    ),
  );
}

String cleanFileName(String input, String fallback) {
  final s = input.replaceAll(RegExp(r'[\\/:*?"<>|]'), '').trim();
  return s.isEmpty ? fallback : (s.length > 80 ? s.substring(0, 80) : s);
}

String timestampName(String prefix) {
  final n = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${prefix}_${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}.pdf';
}

String baseName(String name) =>
    name.toLowerCase().endsWith('.pdf') ? name.substring(0, name.length - 4) : name;

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

void showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Big red full-width button used at the bottom of every tool.
class BigButton extends StatelessWidget {
  const BigButton({super.key, required this.label, required this.icon, this.onPressed, this.busy = false});
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: brandColor, foregroundColor: Colors.white),
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox(
                width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Icon(icon),
        label: Text(busy ? 'Working…' : label,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

/// Standard page layout for each tool: content, big action button, banner ad.
class ToolScaffold extends StatelessWidget {
  const ToolScaffold({super.key, required this.title, required this.body, this.action, this.fab});
  final String title;
  final Widget body;
  final Widget? action;
  final Widget? fab;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700))),
      body: body,
      floatingActionButton: fab,
      bottomNavigationBar: ToolScaffoldBottom(action: action),
    );
  }
}

/// Bottom area: the main action button, then the banner ad.
class ToolScaffoldBottom extends StatelessWidget {
  const ToolScaffoldBottom({super.key, this.action});
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (action != null) Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: action),
          const BannerAdBox(),
        ],
      ),
    );
  }
}

/// Empty state with an icon, a line of text and a button.
class EmptyPrompt extends StatelessWidget {
  const EmptyPrompt({super.key, required this.icon, required this.text, required this.buttonLabel, required this.onPressed, this.note});
  final IconData icon;
  final String text;
  final String buttonLabel;
  final VoidCallback onPressed;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 88, color: brandColor),
            const SizedBox(height: 16),
            Text(text, textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            if (note != null) ...[
              const SizedBox(height: 8),
              Text(note!, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: OutlinedButton.icon(
                onPressed: onPressed,
                icon: const Icon(Icons.folder_open_outlined),
                label: Text(buttonLabel, style: const TextStyle(fontSize: 17)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// Shows the finished PDF before it is saved: every page, scrollable and
/// zoomable. "Back" returns to the tool to change things; "Save" continues.
class ResultPreviewScreen extends StatelessWidget {
  const ResultPreviewScreen({super.key, required this.bytes});
  final Uint8List bytes;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Preview', style: TextStyle(fontWeight: FontWeight.w700)),
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context, false),
        ),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Text('Check every page before saving. Pinch to zoom.',
              style: TextStyle(color: Theme.of(context).hintColor)),
        ),
        Expanded(
          child: PdfPreview(
            build: (_) async => bytes,
            useActions: false, // our own Save/Back buttons below
            canChangePageFormat: false,
            canChangeOrientation: false,
            canDebug: false,
            maxPageWidth: 700,
            scrollViewDecoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest),
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(children: [
            Expanded(
              child: SizedBox(
                height: 54,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, false),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Back', style: TextStyle(fontSize: 17)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: BigButton(label: 'Save', icon: Icons.save_alt, onPressed: () => Navigator.pop(context, true)),
            ),
          ]),
        ),
      ),
    );
  }
}
