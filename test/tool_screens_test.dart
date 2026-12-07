// Widget tests for the PDF tool screens: Lock, Unlock, Compress, Watermark.
// Each screen is started with a PDF already chosen (initialFile), because
// the real file picker needs a phone.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/common.dart';
import 'package:pdf_maker/pdf_tools.dart';
import 'package:pdf_maker/storage.dart';
import 'package:pdf_maker/tool_screens.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'helpers.dart';

void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget app(Widget home) => MaterialApp(home: home);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Uint8List plain; // 3-page PDF, no password
  late Uint8List locked; // the same, locked with "secret1"
  late Directory root;
  late FolderStore store;
  final shared = <String>[]; // file names sent to the share sheet

  setUpAll(() async {
    plain = await makePdf([200, 300, 400]);
    locked = lockPdf(plain, 'plain.pdf', 'secret1');
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('docbox_tools_');
    store = FolderStore(Directory('${root.path}/pdfs'));
    debugStoreOverride = store;
    shared.clear();
    // The share sheet is a phone feature: record what would be shared.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('net.nfet.printing'), (call) async {
      if (call.method == 'sharePdf') shared.add('${(call.arguments as Map)['name']}');
      return 1;
    });
  });

  tearDown(() async {
    debugStoreOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('net.nfet.printing'), null);
    await root.delete(recursive: true);
  });

  /// Real file saving takes several steps, and each needs real time to
  /// finish plus a pump to carry on. Waits until the PDF reaches the share
  /// sheet (the last step), up to 10 s, then lets the snackbar close.
  Future<void> settleIo(WidgetTester tester) async {
    for (var i = 0; i < 200 && shared.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(shared, isNotEmpty, reason: 'the PDF was not saved and shared within 10 s');
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  }

  /// Runs the real PDF work (outside the fake test clock) and settles the UI.
  Future<void> tapAndRun(WidgetTester tester, Finder button) async {
    await tester.tap(button);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
  }

  /// Accepts the "Name your PDF" dialog and lets the file save.
  Future<void> saveWithName(WidgetTester tester, String name) async {
    expect(find.text('Name your PDF'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, name);
    await tester.tap(find.text('Save'));
    await settleIo(tester);
  }

  /// Reads a saved PDF back. Real file reads must run in real time.
  Future<Uint8List> savedBytes(WidgetTester tester, String fileName) async {
    final entries = (await tester.runAsync(store.list))!;
    final e = entries.firstWhere((e) => e.name == fileName,
        orElse: () => throw StateError('$fileName not saved; saved: ${entries.map((e) => e.name)}'));
    return (await tester.runAsync(() => store.read(e)))!;
  }

  group('Empty screens ask for a PDF first', () {
    final cases = <String, Widget>{
      'Protect a PDF with a password': const LockScreen(),
      'Remove a PDF\'s password': const UnlockScreen(),
      'Make a PDF smaller': const CompressScreen(),
      'Add a watermark or page numbers': const StampScreen(),
    };
    cases.forEach((heading, screen) {
      testWidgets('${screen.runtimeType}', (tester) async {
        usePhoneSize(tester);
        await tester.pumpWidget(app(screen));
        expect(find.text(heading), findsOneWidget);
        expect(find.text('Choose a PDF'), findsOneWidget);
        expect(find.byType(BigButton), findsNothing);
      });
    });
  });

  group('Unlock PDF', () {
    Future<void> open(WidgetTester tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(app(UnlockScreen(initialFile: PickedPdf('bank.pdf', locked))));
      await tester.pump();
    }

    testWidgets('shows the file as locked with a password box', (tester) async {
      await open(tester);
      expect(find.text('bank.pdf'), findsOneWidget);
      expect(find.textContaining('Locked'), findsOneWidget);
      expect(find.text('PDF password'), findsOneWidget);
      expect(find.text('Remove password'), findsOneWidget);
    });

    testWidgets('empty password asks for one', (tester) async {
      await open(tester);
      await tapAndRun(tester, find.text('Remove password'));
      expect(find.text('Type the PDF\'s password'), findsOneWidget);
      expect(find.text('Name your PDF'), findsNothing);
    });

    testWidgets('wrong password shows an error and allows another try', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'nope');
      await tapAndRun(tester, find.text('Remove password'));
      expect(find.textContaining('Wrong password'), findsOneWidget);
      expect(find.text('Remove password'), findsOneWidget); // button is usable again
    });

    testWidgets('right password saves a copy that opens without one, then shares it', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField), 'secret1');
      await tapAndRun(tester, find.text('Remove password'));
      expect(find.text('bank_unlocked'), findsOneWidget); // suggested name
      await saveWithName(tester, 'Bank statement');

      final out = await savedBytes(tester, 'Bank statement.pdf');
      expect(needsPassword(out, 'out'), isFalse);
      expect(pageCount(out, 'out'), 3);
      expect(shared, ['Bank statement.pdf']);
    });

    testWidgets('show/hide button reveals the password', (tester) async {
      await open(tester);
      bool obscured() => tester.widget<TextField>(find.byType(TextField)).obscureText;
      expect(obscured(), isTrue);
      await tester.tap(find.byTooltip('Show'));
      await tester.pump();
      expect(obscured(), isFalse);
    });
  });

  group('Lock PDF', () {
    Future<void> open(WidgetTester tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(app(LockScreen(initialFile: PickedPdf('notes.pdf', plain))));
      await tester.pump();
    }

    testWidgets('too-short password is refused', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).at(0), 'abc');
      await tester.enterText(find.byType(TextField).at(1), 'abc');
      await tapAndRun(tester, find.text('Lock with password'));
      expect(find.text('Use at least 4 characters'), findsOneWidget);
    });

    testWidgets('passwords that don\'t match are refused', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).at(0), 'secret1');
      await tester.enterText(find.byType(TextField).at(1), 'secret2');
      await tapAndRun(tester, find.text('Lock with password'));
      expect(find.text('Passwords don\'t match'), findsOneWidget);
    });

    testWidgets('matching passwords save a locked copy', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).at(0), 'secret1');
      await tester.enterText(find.byType(TextField).at(1), 'secret1');
      await tapAndRun(tester, find.text('Lock with password'));
      await saveWithName(tester, 'Notes locked');

      final out = await savedBytes(tester, 'Notes locked.pdf');
      expect(needsPassword(out, 'out'), isTrue);
      final d = PdfDocument(inputBytes: out, password: 'secret1');
      expect(d.pages.count, 3);
      d.dispose();
    });

    testWidgets('Cancel in the name dialog saves nothing', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextField).at(0), 'secret1');
      await tester.enterText(find.byType(TextField).at(1), 'secret1');
      await tapAndRun(tester, find.text('Lock with password'));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await tester.runAsync(store.list), isEmpty);
      expect(shared, isEmpty);
    });
  });

  group('Watermark & page numbers', () {
    Future<void> open(WidgetTester tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(app(StampScreen(initialFile: PickedPdf('report.pdf', plain))));
      await tester.pump();
    }

    testWidgets('both options off asks to turn one on', (tester) async {
      await open(tester);
      await tester.tap(find.text('Watermark'));
      await tester.pump();
      await tester.tap(find.text('Page numbers'));
      await tester.pump();
      await tapAndRun(tester, find.text('Add to PDF'));
      expect(find.text('Turn on a watermark or page numbers first.'), findsOneWidget);
    });

    testWidgets('quick chips fill in the watermark text', (tester) async {
      await open(tester);
      await tester.tap(find.text('CONFIDENTIAL'));
      await tester.pump();
      expect(find.widgetWithText(TextField, 'CONFIDENTIAL'), findsOneWidget);
    });

    testWidgets('adds the watermark and page numbers to the saved PDF', (tester) async {
      await open(tester);
      await tester.tap(find.text('DRAFT'));
      await tester.pump();
      await tapAndRun(tester, find.text('Add to PDF'));
      await saveWithName(tester, 'Report marked');

      final out = await savedBytes(tester, 'Report marked.pdf');
      final d = PdfDocument(inputBytes: out);
      final text = PdfTextExtractor(d).extractText();
      d.dispose();
      expect(text, contains('DRAFT'));
      expect(text, contains('1 / 3'));
    });
  });

  group('Compress PDF', () {
    testWidgets('shows the three levels with Medium chosen', (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(app(CompressScreen(initialFile: PickedPdf('scan.pdf', plain))));
      await tester.pump();
      for (final l in CompressLevel.values) {
        expect(find.text(l.label), findsOneWidget);
      }
      final chosen = tester
          .widgetList<RadioListTile<CompressLevel>>(find.byType(RadioListTile<CompressLevel>))
          .first
          .groupValue;
      expect(chosen, CompressLevel.medium);
      expect(find.text('Compress'), findsOneWidget);
    });
  });
}
