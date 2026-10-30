import 'package:flutter_test/flutter_test.dart';
import 'package:tada/main.dart';
import 'package:tada/services/supabase_service.dart';

void main() {
  setUp(() async {
    await SupabaseService.instance.initialize();
  });

  testWidgets('TaDa dashboard smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const TaDaApp());
    await tester.pumpAndSettle();

    // Verify app brand and header are displayed
    expect(find.text('TaDa'), findsOneWidget);
    expect(find.text('SCRATCHPAD'), findsOneWidget);
    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('New Project'), findsOneWidget);
  });
}
