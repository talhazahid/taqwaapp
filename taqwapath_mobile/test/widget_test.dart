import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:taqwapath_mobile/theme/app_theme.dart';

void main() {
  testWidgets('Theme builds', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: Text('TaqwaPath')),
      ),
    );
    expect(find.text('TaqwaPath'), findsOneWidget);
  });
}
