import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adb/main.dart';

void main() {
  testWidgets('ADB File Transfer dual-pane UI renders and selects files', (
    WidgetTester tester,
  ) async {
    // Give the test viewport a desktop-sized window so dual panes fit cleanly
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(const AdbTransferApp());

    // Verify top bar and both storage panes render
    expect(find.text('ADB File Transfer'), findsOneWidget);
    expect(find.text('PC Storage'), findsOneWidget);
    expect(find.text('Android Storage'), findsOneWidget);

    // Verify transfer buttons exist and start disabled before selecting a file
    final sendButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Send to Phone'),
    );
    expect(sendButton.onPressed, isNull);

    // Tap a PC file and wait past Flutter's 300ms double-tap timeout
    await tester.tap(find.text('boot.img'));
    await tester.pump(const Duration(milliseconds: 350));

    final enabledSendButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Send to Phone'),
    );
    expect(enabledSendButton.onPressed, isNotNull);
  });
}
