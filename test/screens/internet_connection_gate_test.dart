import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:nyam_makaaan2/screens/shared/internet_connection_gate.dart';
import 'package:nyam_makaaan2/screens/shared/no_internet_screen.dart';

void main() {
  testWidgets('shows offline overlay after connection drops and restores app', (
    tester,
  ) async {
    final triggers = StreamController<void>.broadcast();
    var hasInternet = false;
    final connection = InternetConnection.createInstance(
      customCheckOptions: [
        InternetCheckOption(uri: Uri.parse('https://probe.test')),
      ],
      useDefaultOptions: false,
      customConnectivityCheck: (option) async =>
          InternetCheckResult(option: option, isSuccess: hasInternet),
      triggerStream: triggers.stream,
    );

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await connection.dispose();
      await triggers.close();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(
                    body: Center(child: Text('Halaman kedua')),
                  ),
                ),
              ),
              child: const Text('Buka halaman kedua'),
            ),
          ),
        ),
        builder: (context, child) => InternetConnectionGate(
          connection: connection,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NoInternetScreen), findsOneWidget);

    hasInternet = true;
    triggers.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Buka halaman kedua'), findsOneWidget);
    expect(find.byType(NoInternetScreen), findsNothing);

    await tester.tap(find.text('Buka halaman kedua'));
    await tester.pumpAndSettle();
    expect(find.text('Halaman kedua'), findsOneWidget);

    hasInternet = false;
    triggers.add(null);
    await tester.pumpAndSettle();
    expect(find.text('Halaman kedua'), findsOneWidget);
    expect(find.byType(NoInternetScreen), findsOneWidget);

    hasInternet = true;
    triggers.add(null);
    await tester.pumpAndSettle();
    expect(find.byType(NoInternetScreen), findsNothing);
    expect(find.text('Halaman kedua'), findsOneWidget);
  });
}
