// My files: every PDF made in the app, from the phone's Documents/DocBox
// folder (plus any kept inside the app), to open, share, print, rename or
// delete.

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'common.dart';
import 'storage.dart';

String _date(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.day} ${m[d.month - 1]}, ${two(d.hour)}:${two(d.minute)}';
}

/// A file and the place it is kept.
class StoredPdf {
  const StoredPdf(this.store, this.entry);
  final PdfStore store;
  final PdfEntry entry;
}

/// All PDFs, newest first, from the main store and the in-app fallback.
Future<List<StoredPdf>> loadAllPdfs() async {
  final main = await pdfStore();
  final stores = <PdfStore>[main];
  if (main is AndroidPublicStore) stores.add(await privateStore());
  final all = <StoredPdf>[];
  for (final s in stores) {
    try {
      all.addAll((await s.list()).map((e) => StoredPdf(s, e)));
    } catch (_) {/* one place failing shouldn't hide the other */}
  }
  all.sort((a, b) => b.entry.modified.compareTo(a.entry.modified));
  return all;
}

class MyFilesScreen extends StatefulWidget {
  const MyFilesScreen({super.key});
  @override
  State<MyFilesScreen> createState() => _MyFilesScreenState();
}

class _MyFilesScreenState extends State<MyFilesScreen> {
  List<StoredPdf>? _files;
  String _location = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = await pdfStore();
    final files = await loadAllPdfs();
    if (mounted) {
      setState(() {
        _files = files;
        _location = store is AndroidPublicStore ? store.locationLabel : '';
      });
    }
  }

  Future<void> _share(StoredPdf f) async {
    final bytes = await f.store.read(f.entry);
    await Printing.sharePdf(bytes: bytes, filename: f.entry.name);
  }

  Future<void> _rename(StoredPdf f) async {
    final current = baseName(f.entry.name);
    final name = await askFileName(context, current, title: 'Rename PDF', action: 'Rename');
    if (name == null || name == current || !mounted) return;
    try {
      final renamed = await f.store.rename(f.entry, name);
      if (!mounted) return;
      showSnack(context, renamed == null ? 'A file named "$name.pdf" already exists.' : 'Renamed to $name.pdf');
    } catch (_) {
      if (mounted) showSnack(context, 'Could not rename this file.');
    }
    _load();
  }

  Future<void> _delete(StoredPdf f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this PDF?'),
        content: Text('${f.entry.name}\n\nIt will also be removed from your phone\'s Documents folder.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: brandColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await f.store.delete(f.entry);
    } catch (_) {
      if (mounted) showSnack(context, 'Could not delete. Try deleting it from the Files app.');
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final files = _files;
    return ToolScaffold(
      title: 'My files',
      body: files == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              if (_location.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Row(children: [
                    Icon(Icons.folder_outlined, size: 18, color: Theme.of(context).hintColor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('Saved on your phone in $_location',
                          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
                    ),
                  ]),
                ),
              Expanded(
                child: files.isEmpty
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(32),
                          child: Text('PDFs you make will show here.',
                              textAlign: TextAlign.center, style: TextStyle(fontSize: 18)),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: files.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                          itemBuilder: (context, i) {
                            final f = files[i];
                            return ListTile(
                              leading: const Icon(Icons.picture_as_pdf, color: brandColor, size: 36),
                              title: Text(f.entry.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text('${formatBytes(f.entry.size)} · ${_date(f.entry.modified)}'),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(builder: (_) => PdfViewScreen(file: f)),
                              ),
                              trailing: PopupMenuButton<String>(
                                tooltip: 'More',
                                onSelected: (v) {
                                  if (v == 'share') _share(f);
                                  if (v == 'rename') _rename(f);
                                  if (v == 'delete') _delete(f);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                      value: 'share',
                                      child: ListTile(leading: Icon(Icons.share_outlined), title: Text('Share'))),
                                  PopupMenuItem(
                                      value: 'rename',
                                      child: ListTile(
                                          leading: Icon(Icons.drive_file_rename_outline), title: Text('Rename'))),
                                  PopupMenuItem(
                                      value: 'delete',
                                      child: ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete'))),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ]),
    );
  }
}

/// Full-screen PDF viewer with Share and Print buttons.
class PdfViewScreen extends StatelessWidget {
  const PdfViewScreen({super.key, required this.file});
  final StoredPdf file;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(file.entry.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: PdfPreview(
        build: (_) => file.store.read(file.entry),
        pdfFileName: file.entry.name,
        allowPrinting: true,
        allowSharing: true,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
      ),
      bottomNavigationBar: const ToolScaffoldBottom(),
    );
  }
}
