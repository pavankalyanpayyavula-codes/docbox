// Tests for where PDFs are kept:
//  - FolderStore (the in-app fallback) with a real temporary folder
//  - AndroidPublicStore (Documents/DocBox) talking to a fake Android side
//  - loadAllPdfs merging both, newest first

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/my_files.dart';
import 'package:pdf_maker/storage.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final bytes = Uint8List.fromList([37, 80, 68, 70, 45]); // "%PDF-"

  group('FolderStore (inside the app)', () {
    late Directory root;
    late FolderStore store;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('pdf_maker_test_');
      store = FolderStore(Directory('${root.path}/pdfs'));
    });
    tearDown(() => root.delete(recursive: true));

    test('saves with .pdf added and reads it back', () async {
      final e = await store.save(bytes, 'Bill');
      expect(e.name, 'Bill.pdf');
      expect(e.size, bytes.length);
      expect(await store.read(e), bytes);
    });

    test('never overwrites: adds (2), (3)…', () async {
      final names = [for (var i = 0; i < 3; i++) (await store.save(bytes, 'Bill')).name];
      expect(names, ['Bill.pdf', 'Bill (2).pdf', 'Bill (3).pdf']);
    });

    test('lists only PDFs, newest first', () async {
      final old = await store.save(bytes, 'Old');
      await File(old.id).setLastModified(DateTime(2020));
      await store.save(bytes, 'New');
      await File('${store.dir.path}/notes.txt').writeAsString('x');
      expect((await store.list()).map((e) => e.name), ['New.pdf', 'Old.pdf']);
    });

    test('empty list when nothing is saved', () async {
      expect(await store.list(), isEmpty);
    });

    test('rename works, refuses taken names, same name is a no-op', () async {
      final a = await store.save(bytes, 'A');
      final b = await store.save(bytes, 'B');
      expect(await store.rename(b, 'A'), isNull);
      expect((await store.rename(a, 'A'))!.id, a.id);
      final r = await store.rename(a, 'Aadhaar');
      expect(r!.name, 'Aadhaar.pdf');
      expect(await File(a.id).exists(), isFalse);
      expect((await store.list()).map((e) => e.name).toSet(), {'Aadhaar.pdf', 'B.pdf'});
    });

    test('delete removes the file', () async {
      final a = await store.save(bytes, 'A');
      await store.delete(a);
      expect(await store.list(), isEmpty);
    });
  });

  group('AndroidPublicStore (Documents/DocBox)', () {
    const channel = MethodChannel('pdf_maker/storage');
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'sdkInt':
            return 34;
          case 'save':
            return {'id': 'content://media/external/file/7', 'name': '${call.arguments['name']}.pdf', 'size': 5, 'modified': 1764300000000};
          case 'list':
            return [
              {'id': 'content://1', 'name': 'New.pdf', 'size': 2048, 'modified': 1764300000000},
              {'id': 'content://2', 'name': 'Old.pdf', 'size': 1024, 'modified': 1700000000000},
            ];
          case 'read':
            return Uint8List.fromList([1, 2, 3]);
          case 'rename':
            return call.arguments['name'] == 'Taken'
                ? null
                : {'id': call.arguments['id'], 'name': '${call.arguments['name']}.pdf', 'size': 5, 'modified': 1764300000000};
          case 'delete':
            return null;
        }
        return null;
      });
    });
    tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    test('says where files go', () {
      expect(AndroidPublicStore().locationLabel, 'Documents/DocBox');
    });

    test('save sends the name and bytes', () async {
      final e = await AndroidPublicStore().save(bytes, 'Rent agreement');
      expect(calls.single.method, 'save');
      expect(calls.single.arguments['name'], 'Rent agreement');
      expect(calls.single.arguments['bytes'], bytes);
      expect(e.name, 'Rent agreement.pdf');
      expect(e.id, startsWith('content://'));
    });

    test('list turns the answer into entries', () async {
      final list = await AndroidPublicStore().list();
      expect(list.map((e) => e.name), ['New.pdf', 'Old.pdf']);
      expect(list.first.size, 2048);
      expect(list.first.modified, DateTime.fromMillisecondsSinceEpoch(1764300000000));
    });

    test('read, rename (incl. taken name) and delete', () async {
      final s = AndroidPublicStore();
      final e = (await s.list()).first;
      expect(await s.read(e), [1, 2, 3]);
      expect((await s.rename(e, 'Bill'))!.name, 'Bill.pdf');
      expect(await s.rename(e, 'Taken'), isNull);
      await s.delete(e);
      expect(calls.last.method, 'delete');
      expect(calls.last.arguments['id'], e.id);
    });

    test('Android errors reach the app (so it can fall back)', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          channel, (call) async => throw PlatformException(code: 'storage', message: 'disk full'));
      expect(AndroidPublicStore().save(bytes, 'x'), throwsA(isA<PlatformException>()));
    });
  });

  group('pdfStore / loadAllPdfs', () {
    late Directory root;
    setUp(() async {
      root = await Directory.systemTemp.createTemp('pdf_maker_test_');
      debugStoreOverride = FolderStore(root);
    });
    tearDown(() async {
      debugStoreOverride = null;
      await root.delete(recursive: true);
    });

    test('uses the override in tests', () async {
      expect(await pdfStore(), same(debugStoreOverride));
    });

    test('loadAllPdfs returns everything newest first', () async {
      final s = debugStoreOverride!;
      final a = await s.save(bytes, 'First');
      await File(a.id).setLastModified(DateTime(2021));
      await s.save(bytes, 'Second');
      expect((await loadAllPdfs()).map((f) => f.entry.name), ['Second.pdf', 'First.pdf']);
    });
  });
}
