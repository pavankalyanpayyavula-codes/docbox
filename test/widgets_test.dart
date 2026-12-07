// Widget tests: screens show the right things and buttons do the right
// thing. Ads don't load in tests (they need a phone), so ad spaces stay empty.

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_maker/common.dart';
import 'package:pdf_maker/images_to_pdf.dart';
import 'package:pdf_maker/main.dart';
import 'package:pdf_maker/tool_screens.dart';

/// Phone-sized screen (360 × 780).
void usePhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Widget app(Widget home) => MaterialApp(home: home);

void main() {
  group('Home screen', () {
    testWidgets('shows all 9 tools and My files', (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(app(const HomeScreen()));
      for (final t in [
        'Scan document', 'Photos to PDF', 'Sign PDF', 'Merge PDFs',
        'Split PDF', 'Compress PDF', 'Lock PDF', 'Unlock PDF', 'Watermark',
      ]) {
        await tester.scrollUntilVisible(find.text(t), 100);
        expect(find.text(t), findsOneWidget, reason: '$t tile missing');
      }
      expect(find.text('My files'), findsOneWidget);
    });

    testWidgets('tiles open their screens', (tester) async {
      usePhoneSize(tester);
      final screens = {
        'Photos to PDF': 'Turn photos into a PDF',
        'Merge PDFs': 'Join PDFs into one file',
        'Split PDF': 'Take pages out of a PDF',
        'Compress PDF': 'Make a PDF smaller',
        'Lock PDF': 'Protect a PDF with a password',
        'Unlock PDF': 'Remove a PDF\'s password',
        'Watermark': 'Add a watermark or page numbers',
      };
      await tester.pumpWidget(app(const HomeScreen()));
      for (final entry in screens.entries) {
        await tester.ensureVisible(find.text(entry.key));
        await tester.pumpAndSettle();
        await tester.tap(find.text(entry.key));
        await tester.pumpAndSettle();
        expect(find.text(entry.value), findsOneWidget, reason: '${entry.key} did not open');
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    });

    testWidgets('fits on a small phone without overflow', (tester) async {
      tester.view.physicalSize = const Size(720, 1280); // 320 × 569 at 2.25x
      tester.view.devicePixelRatio = 2.25;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(const HomeScreen()));
      expect(tester.takeException(), isNull);
    });

    testWidgets('works with large text (accessibility)', (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
          child: const HomeScreen(),
        ),
      ));
      expect(tester.takeException(), isNull);
    });
  });

  group('Photos to PDF', () {
    testWidgets('empty state offers gallery and camera, no Create button yet', (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(app(const ImagesToPdfScreen()));
      expect(find.text('Choose photos'), findsOneWidget);
      expect(find.text('Take a photo'), findsOneWidget);
      expect(find.textContaining('Create PDF'), findsNothing);
    });

    testWidgets('shows pages and the Create button when photos are given', (tester) async {
      usePhoneSize(tester);
      final pics = [for (var i = 0; i < 3; i++) PickedImage(_tinyPng)];
      await tester.pumpWidget(app(ImagesToPdfScreen(initial: pics)));
      await tester.pump();
      expect(find.text('Page 1'), findsOneWidget);
      expect(find.text('Page 3'), findsOneWidget);
      expect(find.text('Create PDF · 3 pages'), findsOneWidget);
    });

    testWidgets('delete removes a page and updates the count', (tester) async {
      usePhoneSize(tester);
      final pics = [for (var i = 0; i < 2; i++) PickedImage(_tinyPng)];
      await tester.pumpWidget(app(ImagesToPdfScreen(initial: pics)));
      await tester.pump();
      await tester.tap(find.byTooltip('Delete').first);
      await tester.pump();
      expect(find.text('Page 2'), findsNothing);
      expect(find.text('Create PDF · 1 page'), findsOneWidget);
    });

    testWidgets('rotate turns the preview', (tester) async {
      usePhoneSize(tester);
      final pic = PickedImage(_tinyPng);
      await tester.pumpWidget(app(ImagesToPdfScreen(initial: [pic])));
      await tester.pump();
      await tester.tap(find.byTooltip('Rotate'));
      await tester.pump();
      expect(pic.quarterTurns, 1);
      expect(tester.widget<RotatedBox>(find.byType(RotatedBox)).quarterTurns, 1);
    });

    testWidgets('options sheet has page size, margin and page numbers', (tester) async {
      usePhoneSize(tester);
      await tester.pumpWidget(app(const ImagesToPdfScreen()));
      await tester.tap(find.byTooltip('Options'));
      await tester.pumpAndSettle();
      expect(find.text('A4'), findsOneWidget);
      expect(find.text('Letter'), findsOneWidget);
      expect(find.text('White margin around photos'), findsOneWidget);
      expect(find.text('Page numbers'), findsOneWidget);
    });
  });

  group('Name your PDF dialog', () {
    Future<String?> openDialog(WidgetTester tester, {required Future<void> Function() act}) async {
      String? result = 'not set';
      await tester.pumpWidget(app(Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => result = await askFileName(context, 'Scan_1'),
            child: const Text('open'),
          ),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await act();
      await tester.pumpAndSettle();
      return result;
    }

    testWidgets('suggests a name and returns the typed one, cleaned', (tester) async {
      final r = await openDialog(tester, act: () async {
        expect(find.text('Scan_1'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'my/bill?');
        await tester.tap(find.text('Save'));
      });
      expect(r, 'mybill');
    });

    testWidgets('Cancel returns nothing', (tester) async {
      final r = await openDialog(tester, act: () => tester.tap(find.text('Cancel')));
      expect(r, isNull);
    });

    testWidgets('empty name falls back to the suggestion', (tester) async {
      final r = await openDialog(tester, act: () async {
        await tester.enterText(find.byType(TextField), '   ');
        await tester.tap(find.text('Save'));
      });
      expect(r, 'Scan_1');
    });
  });

  group('Tool screens start empty with one clear button', () {
    final cases = <String, Widget>{
      'Choose PDFs': const MergeScreen(),
      'Choose a PDF': const SplitScreen(),
    };
    cases.forEach((button, screen) {
      testWidgets('${screen.runtimeType} shows "$button"', (tester) async {
        usePhoneSize(tester);
        await tester.pumpWidget(app(screen));
        expect(find.text(button), findsOneWidget);
        expect(find.byType(BigButton), findsNothing); // no action until a file is picked
      });
    });
  });
}

// 1×1 white PNG.
final _tinyPng = Uint8List.fromList(const [
  137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31,
  21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84, 120, 156, 99, 248, 255, 255, 63, 0, 5, 254, 2, 254, 167, 53,
  129, 132, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
]);
