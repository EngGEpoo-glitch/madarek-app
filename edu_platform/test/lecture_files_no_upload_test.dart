import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:madarek/core/providers/auth_provider.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/features/lecture/presentation/pages/lecture_details_page.dart';
import 'package:madarek/shared/models/app_user.dart';

/// The pilot hands material over as a link: the app has no Storage, so an
/// upload it cannot do must not be offered in words either. A teacher with no
/// files yet is the case where the promise used to appear.
void main() {
  testWidgets('the empty files tab asks for a link, never for an upload', (
    tester,
  ) async {
    const teacher = AppUser(
      id: 'teacher-001',
      name: 'د. محمد أحمد',
      role: UserRole.teacher,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          lectureRepositoryProvider.overrideWithValue(MockLectureRepository()),
          lectureContentRepositoryProvider.overrideWithValue(
            MockLectureContentRepository(),
          ),
          authControllerProvider.overrideWith(
            (ref) => AuthController(MockAuthRepository())..syncUser(teacher),
          ),
        ],
        child: const MaterialApp(
          home: LectureDetailsPage(lectureId: 'lecture-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('الملفات'));
    await tester.pumpAndSettle();

    expect(find.text('إضافة لينك ملف (درايف)'), findsOneWidget);
    expect(find.textContaining('ضيف لينك ملف من درايف'), findsOneWidget);
    expect(find.textContaining('ارفع'), findsNothing);
    expect(find.textContaining('رفع ملف'), findsNothing);
  });
}
