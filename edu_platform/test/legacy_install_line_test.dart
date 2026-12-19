import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/auth/presentation/pages/login_page.dart';
import 'package:madarek/features/update/data/update_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The "your copy is old, install the new one" line belongs to the sign-in
/// screen, and only when an update was actually refused for its signature: a
/// healthy install must never be told its copy is old.
void main() {
  Future<void> pumpLogin(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
        ],
        child: const MaterialApp(home: LoginPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the line shows after a refused signature', (tester) async {
    SharedPreferences.setMockInitialValues({
      UpdateMemory.signatureRefusedKey: true,
    });
    await pumpLogin(tester);
    expect(find.byKey(const Key('legacy-install-line')), findsOneWidget);
    expect(find.textContaining('احذفه وثبّت النسخة الجديدة'), findsOneWidget);
  });

  testWidgets('the line stays away on a healthy install', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pumpLogin(tester);
    expect(find.byKey(const Key('legacy-install-line')), findsNothing);
  });
}
