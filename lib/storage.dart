// Where PDFs are kept.
//
// On Android: the phone's Documents/DocBox folder (see
// android/MainActivity.kt). Files show up in the Files app and stay after the
// app is uninstalled. Android 10+ needs no permission; Android 8–9 asks once.
//
// If that ever fails (or on other platforms and in tests), PDFs are kept in
// the app's own private folder instead.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

class PdfEntry {
  const PdfEntry({required this.id, required this.name, required this.size, required this.modified});
  final String id; // a content:// address or a file path
  final String name; // with .pdf
  final int size;
  final DateTime modified;

  factory PdfEntry.fromMap(Map<Object?, Object?> m) => PdfEntry(
        id: m['id']! as String,
        name: m['name']! as String,
        size: (m['size']! as num).toInt(),
        modified: DateTime.fromMillisecondsSinceEpoch((m['modified']! as num).toInt()),
      );
}

abstract class PdfStore {
  /// Shown to the user, e.g. "Saved to Documents/DocBox".
  String get locationLabel;

  /// Saves under [baseName] (no .pdf). Never overwrites: adds (2), (3)…
  Future<PdfEntry> save(Uint8List bytes, String baseName);

  /// Newest first.
  Future<List<PdfEntry>> list();

  Future<Uint8List> read(PdfEntry entry);

  /// Returns the renamed entry, or null if another file has that name.
  Future<PdfEntry?> rename(PdfEntry entry, String newBaseName);

  Future<void> delete(PdfEntry entry);
}

// ---------------- Documents/DocBox (Android) ----------------

class AndroidPublicStore implements PdfStore {
  AndroidPublicStore([MethodChannel? channel]) : _ch = channel ?? const MethodChannel('pdf_maker/storage');
  final MethodChannel _ch;

  @override
  String get locationLabel => 'Documents/DocBox';

  @override
  Future<PdfEntry> save(Uint8List bytes, String baseName) async =>
      PdfEntry.fromMap((await _ch.invokeMapMethod<Object?, Object?>('save', {'name': baseName, 'bytes': bytes}))!);

  @override
  Future<List<PdfEntry>> list() async {
    final raw = await _ch.invokeListMethod<Map<Object?, Object?>>('list') ?? [];
    return raw.map(PdfEntry.fromMap).toList();
  }

  @override
  Future<Uint8List> read(PdfEntry entry) async => (await _ch.invokeMethod<Uint8List>('read', {'id': entry.id}))!;

  @override
  Future<PdfEntry?> rename(PdfEntry entry, String newBaseName) async {
    final m = await _ch.invokeMapMethod<Object?, Object?>('rename', {'id': entry.id, 'name': newBaseName});
    return m == null ? null : PdfEntry.fromMap(m);
  }

  @override
  Future<void> delete(PdfEntry entry) => _ch.invokeMethod('delete', {'id': entry.id});

  Future<int> sdkInt() async => await _ch.invokeMethod<int>('sdkInt') ?? 0;
}

// ---------------- app's private folder (fallback, tests) ----------------

class FolderStore implements PdfStore {
  FolderStore(this.dir);
  final Directory dir;

  @override
  String get locationLabel => 'My files (inside the app)';

  Future<Directory> _ready() async {
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  PdfEntry _entry(File f) {
    final s = f.statSync();
    return PdfEntry(id: f.path, name: f.uri.pathSegments.last, size: s.size, modified: s.modified);
  }

  @override
  Future<PdfEntry> save(Uint8List bytes, String baseName) async {
    final d = await _ready();
    var file = File('${d.path}/$baseName.pdf');
    var n = 2;
    while (await file.exists()) {
      file = File('${d.path}/$baseName ($n).pdf');
      n++;
    }
    await file.writeAsBytes(bytes, flush: true);
    return _entry(file);
  }

  @override
  Future<List<PdfEntry>> list() async {
    final d = await _ready();
    final files = d.listSync().whereType<File>().where((f) => f.path.toLowerCase().endsWith('.pdf')).toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files.map(_entry).toList();
  }

  @override
  Future<Uint8List> read(PdfEntry entry) => File(entry.id).readAsBytes();

  @override
  Future<PdfEntry?> rename(PdfEntry entry, String newBaseName) async {
    final file = File(entry.id);
    final target = File('${file.parent.path}/$newBaseName.pdf');
    if (target.path == file.path) return entry;
    if (await target.exists()) return null;
    return _entry(await file.rename(target.path));
  }

  @override
  Future<void> delete(PdfEntry entry) => File(entry.id).delete();
}

// ---------------- choosing the store ----------------

/// Tests can set this to use a temporary folder.
@visibleForTesting
PdfStore? debugStoreOverride;

PdfStore? _store;

Future<PdfStore> privateStore() async {
  final docs = await getApplicationDocumentsDirectory();
  return FolderStore(Directory('${docs.path}/pdfs'));
}

/// The store to use. On Android 8–9 this asks for storage access once;
/// if the user says no, PDFs stay inside the app.
Future<PdfStore> pdfStore() async {
  if (debugStoreOverride != null) return debugStoreOverride!;
  if (_store != null) return _store!;
  if (!Platform.isAndroid) return _store = await privateStore();
  final android = AndroidPublicStore();
  try {
    if (await android.sdkInt() < 29) {
      final status = await Permission.storage.request();
      if (!status.isGranted) return await privateStore(); // ask again next time
    }
    return _store = android;
  } catch (_) {
    return _store = await privateStore();
  }
}
