import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nyam_makaaan2/screens/shared/no_internet_screen.dart';

void main() {
  testWidgets('shows offline message and retries when tapped', (tester) async {
    var retryCount = 0;

    await tester.pumpWidget(
      MaterialApp(home: NoInternetScreen(onRetry: () => retryCount++)),
    );

    expect(find.text('Tidak ada koneksi internet'), findsOneWidget);
    expect(
      find.text('Periksa koneksi internet Anda, lalu coba lagi.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Coba Lagi'));

    expect(retryCount, 1);
  });
}
