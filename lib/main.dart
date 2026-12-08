// DocBox: PDF All in One. A simple PDF app with AdMob ads.
// Tools: Scan, Photos to PDF (with photo editor), Sign, Merge, Split, Compress,
// Lock (password), Watermark & page numbers, plus My files.
// Ads: a banner at the bottom of every screen, and a full-screen ad after a
// PDF is made (at most once a minute), just before the share/save screen.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ads.dart';
import 'common.dart';
import 'images_to_pdf.dart';
import 'my_files.dart';
import 'sign.dart';
import 'tool_screens.dart';

/// Shown in the store listing and required by Google Play inside the app.
const privacyPolicyUrl = 'https://pavankalyan24.vercel.app/docbox/privacy.html';

/// Opens the privacy policy in the phone's browser.
Future<void> openPrivacyPolicy() =>
    launchUrl(Uri.parse(privacyPolicyUrl), mode: LaunchMode.externalApplication);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Ads.instance.init();
  runApp(const PdfMakerApp());
}

class PdfMakerApp extends StatelessWidget {
  const PdfMakerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DocBox',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: brandColor),
      darkTheme: ThemeData(useMaterial3: true, colorSchemeSeed: brandColor, brightness: Brightness.dark),
      home: const HomeScreen(),
    );
  }
}

class _Tool {
  const _Tool(this.title, this.subtitle, this.icon, this.open);
  final String title;
  final String subtitle;
  final IconData icon;
  final void Function(BuildContext) open;
}

void _push(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

/// Google's free on-device scanner: finds the paper edges, crops,
/// straightens, and offers filters (like black & white).
Future<void> _scan(BuildContext context) async {
  final scanner = DocumentScanner(
    options: DocumentScannerOptions(
      documentFormats: {DocumentFormat.jpeg},
      mode: ScannerMode.full,
      pageLimit: 30,
      isGalleryImport: true,
    ),
  );
  try {
    final result = await scanner.scanDocument();
    final pages = <PickedImage>[];
    for (final path in result.images ?? const <String>[]) {
      pages.add(PickedImage(await File(path).readAsBytes()));
    }
    if (pages.isEmpty || !context.mounted) return;
    _push(context, ImagesToPdfScreen(initial: pages, title: 'Scanned pages', filePrefix: 'Scan'));
  } catch (e) {
    final text = e.toString().toLowerCase();
    if (!text.contains('cancel') && context.mounted) {
      showSnack(context, 'Scanner not available. Update Google Play services and try again.');
    }
  } finally {
    scanner.close();
  }
}

final _tools = <_Tool>[
  _Tool('Scan document', 'Auto-crop & clean', Icons.document_scanner_outlined, _scan),
  _Tool('Photos to PDF', 'Gallery or camera', Icons.add_photo_alternate_outlined,
      (c) => _push(c, const ImagesToPdfScreen())),
  _Tool('Sign PDF', 'Draw & place', Icons.draw_outlined, (c) => _push(c, const SignPdfScreen())),
  _Tool('Merge PDFs', 'Join into one', Icons.merge_type, (c) => _push(c, const MergeScreen())),
  _Tool('Split PDF', 'Take out pages', Icons.call_split, (c) => _push(c, const SplitScreen())),
  _Tool('Compress PDF', 'Make it smaller', Icons.compress, (c) => _push(c, const CompressScreen())),
  _Tool('Lock PDF', 'Add a password', Icons.lock_outline, (c) => _push(c, const LockScreen())),
  _Tool('Unlock PDF', 'Remove a password', Icons.lock_open_outlined, (c) => _push(c, const UnlockScreen())),
  _Tool('Watermark', 'Text & page numbers', Icons.branding_watermark_outlined,
      (c) => _push(c, const StampScreen())),
];

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('DocBox', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          TextButton.icon(
            onPressed: () => _push(context, const MyFilesScreen()),
            icon: const Icon(Icons.folder_outlined),
            label: const Text('My files'),
          ),
          ValueListenableBuilder<bool>(
            valueListenable: Ads.instance.privacyOptionsRequired,
            builder: (context, required, _) => PopupMenuButton<void>(
              tooltip: 'More',
              itemBuilder: (_) => [
                PopupMenuItem(onTap: openPrivacyPolicy, child: const Text('Privacy policy')),
                // Only for users (EU/UK) who must be able to change ad consent.
                if (required)
                  PopupMenuItem(onTap: Ads.instance.showPrivacyOptions, child: const Text('Privacy settings')),
              ],
            ),
          ),
        ],
      ),
      body: GridView.count(
        padding: const EdgeInsets.all(16),
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.25,
        children: [
          for (final (i, t) in _tools.indexed)
            Material(
              color: i == 0 ? brandColor : scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => t.open(context),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(t.icon, size: 34, color: i == 0 ? Colors.white : brandColor),
                      const Spacer(),
                      Text(t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w800, color: i == 0 ? Colors.white : null)),
                      Text(t.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13,
                              color: i == 0 ? Colors.white70 : Theme.of(context).hintColor)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: const ToolScaffoldBottom(),
    );
  }
}
