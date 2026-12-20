import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:madarek/app.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_repository.dart';
import 'package:madarek/features/student/data/repositories/mock_student_repository.dart';
import 'package:madarek/features/student/presentation/providers/student_providers.dart';

void main() {
  testWidgets('Splash, login, and role dashboards use mock data', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(MockAuthRepository()),
          lectureRepositoryProvider.overrideWithValue(MockLectureRepository()),
          lectureContentRepositoryProvider.overrideWithValue(
            MockLectureContentRepository(),
          ),
          studentRepositoryProvider.overrideWithValue(MockStudentRepository()),
        ],
        child: const MadarekApp(),
      ),
    );

    // Splash is the logo alone now, no wordmark or slogan.
    expect(find.bySemanticsLabel('شعار برهان'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 5600));
    await tester.pumpAndSettle();

    expect(find.text('أهلًا بيك في برهان'), findsOneWidget);
    await tester.ensureVisible(find.text('إنشاء حساب جديد كطالب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء حساب جديد كطالب'));
    await tester.pumpAndSettle();
    expect(find.text('تحقق من الكود'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'ABC12345');
    await tester.tap(find.text('تحقق من الكود'));
    await tester.pumpAndSettle();
    expect(find.text('اسم الطالب'), findsOneWidget);
    expect(find.text('رقم هاتف ولي الأمر'), findsOneWidget);
    expect(find.text('الصف الدراسي'), findsOneWidget);
    expect(find.text('لدي حساب بالفعل — تسجيل الدخول'), findsOneWidget);
    await tester.ensureVisible(find.text('لدي حساب بالفعل — تسجيل الدخول'));
    await tester.tap(find.text('لدي حساب بالفعل — تسجيل الدخول'));
    await tester.pumpAndSettle();

    final roles = [
      ('admin-001', 'مدير المنصة'),
      ('teacher-001', 'د. محمد أحمد'),
      ('student-001', 'أحمد محمد'),
    ];

    for (final (index, (identifier, userName)) in roles.indexed) {
      if (index == 2) {
        // The student gate takes the code alone.
        await tester.tap(find.text('طالب'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'ABC12345');
      } else {
        // Staff (and the admin, secretly) use the teacher gate.
        await tester.tap(find.text('مدرس'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).first,
          '$identifier@madarek.com',
        );
        await tester.enterText(find.byType(TextField).last, 'test-password');
      }
      await tester.ensureVisible(find.text('دخول'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('دخول'));
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      expect(
        find.textContaining(userName),
        index == 2 ? findsNWidgets(2) : findsOneWidget,
      );
      if (index == 0) {
        expect(find.text('إدارة المنصة'), findsOneWidget);
        expect(find.text('إجمالي المدرسين'), findsOneWidget);
        expect(find.text('توليد الأكواد'), findsOneWidget);
      } else {
        expect(find.text('مقدمة في الأحياء'), findsOneWidget);
        if (index == 2) {
          expect(find.textContaining('رقم الطالب:'), findsOneWidget);
          // The taller dashboard keeps the second locked lecture below
          // the fold; it is built after scrolling the lecture list.
          expect(
            find.textContaining('اخلص المحاضرة اللي قبلي الأول'),
            findsOneWidget,
          );
          await tester.drag(find.byType(ListView), const Offset(0, -320));
          await tester.pumpAndSettle();
          expect(
            find.textContaining('اخلص المحاضرة اللي قبلي الأول'),
            findsWidgets,
          );
        }
      }

      await tester.tap(find.byTooltip('تسجيل الخروج'));
      await tester.pumpAndSettle();
      expect(find.text('أهلًا بيك في برهان'), findsOneWidget);
    }
  });
}
