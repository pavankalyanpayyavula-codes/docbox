// Widget tests for the home screen's Privacy settings menu and the
// My files screen (list, rename, delete), using a temporary folder.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/ads.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/my_files.dart';
import 'package:pdf_maker/storage.dart';

void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget app(Widget home) => MaterialApp(home: home);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('⋮ menu: Privacy policy and Privacy settings', () {
    tearDown(() => Ads.instance.privacyOptionsRequired.value = false);

    Future<void> openMenu(WidgetTester tester) async {
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
    }

    testWidgets('Privacy policy is always there; Privacy settings only when required', (tester) async {
      usePhoneSize(tester);
      Ads.instance.privacyOptionsRequired.value = false;
      await tester.pumpWidget(app(const HomeScreen()));
      await openMenu(tester);
      expect(find.text('Privacy policy'), findsOneWidget);
      expect(find.text('Privacy settings'), findsNothing);
    });

    testWidgets('Privacy settings shown when consent options are required', (tester) async {
      usePhoneSize(tester);
      Ads.instance.privacyOptionsRequired.value = true;
      await tester.pumpWidget(app(const HomeScreen()));
      await openMenu(tester);
      expect(find.text('Privacy policy'), findsOneWidget);
      expect(find.text('Privacy settings'), findsOneWidget);
    });

    testWidgets('Privacy settings appears as soon as the requirement becomes known', (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(app(const HomeScreen()));
      Ads.instance.privacyOptionsRequired.value = true;
      await tester.pump();
      await openMenu(tester);
      expect(find.text('Privacy settings'), findsOneWidget);
    });

    testWidgets('Privacy policy opens the published policy page', (tester) async {
      usePhoneSize(tester);
      // The browser is a phone feature: record which address would open.
      final opened = <String>[];
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      for (final name in ['plugins.flutter.io/url_launcher', 'plugins.flutter.io/url_launcher_android']) {
        messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
          if (call.method.toLowerCase().contains('launch') || call.method.contains('openUrl')) {
            opened.add('${(call.arguments as Map)['url']}');
          }
          return true;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(MethodChannel(name), null));
      }
      await tester.pumpWidget(app(const HomeScreen()));
      await openMenu(tester);
      await tester.tap(find.text('Privacy policy'));
      await tester.pumpAndSettle();
      expect(opened, [privacyPolicyUrl]);
      expect(privacyPolicyUrl, 'https://pavankalyan24.vercel.app/docbox/privacy.html');
    });
  });

  group('My files screen', () {
    late Directory root;
    late FolderStore store;
    final bytes = Uint8List.fromList([37, 80, 68, 70, 45]); // "%PDF-"

    setUp(() async {
      root = await Directory.systemTemp.createTemp('docbox_files_');
      store = FolderStore(Directory('${root.path}/pdfs'));
      debugStoreOverride = store;
    });

    tearDown(() async {
      debugStoreOverride = null;
      await root.delete(recursive: true);
    });

    /// Lets real file reads finish (they need real time), a few rounds, so
    /// reloads that start after a rename or delete also complete.
    Future<void> settleFiles(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'still loading');
      await tester.pumpAndSettle();
    }

    Future<void> open(WidgetTester tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(app(const MyFilesScreen()));
      await settleFiles(tester);
    }

    Future<void> openMenuFor(WidgetTester tester, String name, String action) async {
      await tester.tap(find.descendant(
          of: find.widgetWithText(ListTile, name), matching: find.byTooltip('More')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }


    testWidgets('empty state', (tester) async {
      await open(tester);
      expect(find.text('PDFs you make will show here.'), findsOneWidget);
    });

    testWidgets('lists saved PDFs, newest first, with size', (tester) async {
      await tester.runAsync(() async {
        final old = await store.save(bytes, 'Old bill');
        await File(old.id).setLastModified(DateTime(2020));
        await store.save(bytes, 'New bill');
      });
      await open(tester);
      final titles = tester
          .widgetList<ListTile>(find.byType(ListTile))
          .map((t) => (t.title as Text).data)
          .toList();
      expect(titles, ['New bill.pdf', 'Old bill.pdf']);
      expect(find.textContaining('5 B'), findsNWidgets(2));
    });

    testWidgets('rename changes the file name', (tester) async {
      await tester.runAsync(() => store.save(bytes, 'Scan_1'));
      await open(tester);
      await openMenuFor(tester, 'Scan_1.pdf', 'Rename');
      expect(find.text('Rename PDF'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Aadhaar');
      await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
      await settleFiles(tester);
      expect(find.text('Aadhaar.pdf'), findsOneWidget);
      expect(find.text('Scan_1.pdf'), findsNothing);
      expect(find.text('Renamed to Aadhaar.pdf'), findsOneWidget);
    });

    testWidgets('rename to a taken name is refused', (tester) async {
      await tester.runAsync(() async {
        await store.save(bytes, 'A');
        await store.save(bytes, 'B');
      });
      await open(tester);
      await openMenuFor(tester, 'B.pdf', 'Rename');
      await tester.enterText(find.byType(TextField), 'A');
      await tester.tap(find.widgetWithText(FilledButton, 'Rename'));
      await settleFiles(tester);
      expect(find.text('A file named "A.pdf" already exists.'), findsOneWidget);
      expect(find.text('B.pdf'), findsOneWidget);
    });

    testWidgets('delete asks first; Cancel keeps the file', (tester) async {
      await tester.runAsync(() => store.save(bytes, 'Keep me'));
      await open(tester);
      await openMenuFor(tester, 'Keep me.pdf', 'Delete');
      expect(find.text('Delete this PDF?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await settleFiles(tester);
      expect(find.text('Keep me.pdf'), findsOneWidget);
    });

    testWidgets('delete removes the file after confirming', (tester) async {
      await tester.runAsync(() => store.save(bytes, 'Old'));
      await open(tester);
      await openMenuFor(tester, 'Old.pdf', 'Delete');
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await settleFiles(tester);
      expect(find.text('Old.pdf'), findsNothing);
      expect(await tester.runAsync(store.list), isEmpty);
    });
  });
}
