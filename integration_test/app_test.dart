// Runs the REAL app on a connected phone or emulator:
//   flutter test integration_test
// It opens every tool, checks it loads, and goes back. Steps that need a
// person (picking files, camera, scanner, share sheet) are in TESTING.md.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pdf_maker/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app starts and every tool opens', (tester) async {
    app.main();
    await tester.pumpAndSettle(const Duration(seconds: 3));

    // Google's consent form may appear on first start in some regions.
    expect(find.text('DocBox'), findsWidgets);

    const tools = {
      'Photos to PDF': 'Turn photos into a PDF',
      'Sign PDF': 'Sign a PDF on your phone',
      'Merge PDFs': 'Join PDFs into one file',
      'Split PDF': 'Take pages out of a PDF',
      'Compress PDF': 'Make a PDF smaller',
      'Lock PDF': 'Protect a PDF with a password',
      'Unlock PDF': 'Remove a PDF\'s password',
      'Watermark': 'Add a watermark or page numbers',
    };
    for (final t in tools.entries) {
      await tester.ensureVisible(find.text(t.key));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.key));
      await tester.pumpAndSettle();
      expect(find.text(t.value), findsOneWidget, reason: '${t.key} did not open');
      await tester.pageBack();
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('My files'));
    await tester.pumpAndSettle();
    expect(find.byType(ListView).evaluate().isNotEmpty || find.text('PDFs you make will show here.').evaluate().isNotEmpty,
        isTrue);
  });

  testWidgets('test ads load (banner appears within 15 s)', (tester) async {
    app.main();
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    // AdWidget is the banner. If this fails: check internet, the
    // INTERNET permission and the AdMob App ID in AndroidManifest.xml.
    expect(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'AdWidget'), findsWidgets);
  });
}
