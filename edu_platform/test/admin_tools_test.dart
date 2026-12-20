// Admin tools Yousef approved: code count chosen by the admin (1 upward,
// no preset 50, no ceiling), add/delete packages with confirmation, add
// teacher, and archive/restore a teacher instead of deleting them.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:madarek/core/error/failures.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/admin/data/repositories/mock_admin_repository.dart';
import 'package:madarek/features/admin/domain/code_batches.dart';
import 'package:madarek/features/admin/presentation/pages/code_generation_page.dart';
import 'package:madarek/features/admin/presentation/pages/packages_management_page.dart';
import 'package:madarek/features/admin/presentation/pages/teacher_management_page.dart';
import 'package:madarek/features/admin/presentation/providers/admin_providers.dart';

Widget _scoped(Widget home, {bool dark = false, MockAdminRepository? repo}) =>
    ProviderScope(
      overrides: [
        adminRepositoryProvider.overrideWithValue(
          repo ?? MockAdminRepository(),
        ),
      ],
      child: MaterialApp(
        theme: dark ? BorhanTheme.dark : BorhanTheme.light,
        home: Scaffold(body: home),
      ),
    );

void main() {
  group('code count chosen by the admin', () {
    test('batch sizes: 1, a full chunk, and a large count', () {
      expect(codeBatchSizes(1), [1]);
      expect(codeBatchSizes(200), [200]);
      expect(codeBatchSizes(201), [200, 1]);
      expect(codeBatchSizes(10000).fold<int>(0, (a, b) => a + b), 10000);
      expect(() => codeBatchSizes(0), throwsArgumentError);
    });

    test('generates exactly 1 and exactly a large count', () async {
      final repo = MockAdminRepository();
      final one = await repo.generateCodes(
        teacherId: 'teacher-001',
        packageId: 'package-30',
        count: 1,
      );
      expect(one, hasLength(1));

      final many = await repo.generateCodes(
        teacherId: 'teacher-001',
        packageId: 'package-30',
        count: 1500,
      );
      expect(many, hasLength(1500));
      expect(many.toSet(), hasLength(1500));

      await expectLater(
        repo.generateCodes(
          teacherId: 'teacher-001',
          packageId: 'package-30',
          count: 0,
        ),
        throwsA(isA<AppFailure>()),
      );
    });

    for (final dark in [false, true]) {
      testWidgets('count field starts empty in ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        await tester.pumpWidget(
          _scoped(const CodeGenerationPage(), dark: dark),
        );
        await tester.pumpAndSettle();
        final field = tester.widget<TextField>(
          find.widgetWithText(TextField, 'عدد الأكواد'),
        );
        expect(field.controller?.text, isEmpty);
        expect(find.textContaining('مفيش عدد تلقائي'), findsOneWidget);
      });
    }
  });

  group('packages', () {
    test('delete removes the package, add still works', () async {
      final repo = MockAdminRepository();
      final created = await repo.createPackage(
        name: 'باقة تجريبية',
        codeCount: 10,
        durationDays: 30,
        price: 100,
      );
      expect((await repo.getPackages()).any((p) => p.id == created.id), isTrue);
      await repo.deletePackage(created.id);
      expect(
        (await repo.getPackages()).any((p) => p.id == created.id),
        isFalse,
      );
    });

    for (final dark in [false, true]) {
      testWidgets(
        'deleting a package asks first in ${dark ? 'dark' : 'light'}',
        (tester) async {
          final repo = MockAdminRepository();
          await tester.pumpWidget(
            _scoped(const PackagesManagementPage(), dark: dark, repo: repo),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('delete-package-package-30')));
          await tester.pumpAndSettle();
          // Confirmation first: nothing deleted yet.
          expect(find.textContaining('مسح باقة'), findsOneWidget);
          expect(
            (await repo.getPackages()).any((p) => p.id == 'package-30'),
            isTrue,
          );
          await tester.tap(find.text('إلغاء'));
          await tester.pumpAndSettle();
          expect(
            (await repo.getPackages()).any((p) => p.id == 'package-30'),
            isTrue,
          );

          await tester.tap(find.byKey(const Key('delete-package-package-30')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('confirm-delete-package')));
          await tester.pumpAndSettle();
          expect(
            (await repo.getPackages()).any((p) => p.id == 'package-30'),
            isFalse,
          );
        },
      );
    }
  });

  group('teachers', () {
    test('add teacher, archive, and restore — nothing deleted', () async {
      final repo = MockAdminRepository();
      final added = await repo.saveTeacher(
        name: 'أ. سارة',
        email: 'sara@example.com',
        phone: '01000000003',
        allowedGrades: [3],
        initialPassword: 'secret1',
      );
      expect(added.isActive, isTrue);

      await repo.setTeacherArchived(teacherId: added.id, archived: true);
      var page = await repo.getTeachers();
      final archived = page.teachers.singleWhere((t) => t.id == added.id);
      expect(archived.isArchived, isTrue);

      await repo.setTeacherArchived(teacherId: added.id, archived: false);
      page = await repo.getTeachers();
      final restored = page.teachers.singleWhere((t) => t.id == added.id);
      expect(restored.isActive, isTrue);
      expect(restored.name, 'أ. سارة');
    });

    for (final dark in [false, true]) {
      testWidgets(
        'archive asks first, then restore in ${dark ? 'dark' : 'light'}',
        (tester) async {
          final repo = MockAdminRepository();
          await tester.pumpWidget(
            _scoped(const TeacherManagementPage(), dark: dark, repo: repo),
          );
          await tester.pumpAndSettle();
          expect(find.text('إضافة مدرس'), findsOneWidget);

          await tester.tap(
            find.byKey(const Key('archive-teacher-teacher-001')),
          );
          await tester.pumpAndSettle();
          expect(find.textContaining('أرشفة'), findsWidgets);
          expect(find.textContaining('مفيش حاجة هتتمسح'), findsOneWidget);
          await tester.tap(find.byKey(const Key('confirm-archive-teacher')));
          await tester.pumpAndSettle();
          expect(find.text('مؤرشف'), findsOneWidget);
          expect(
            find.byKey(const Key('restore-teacher-teacher-001')),
            findsOneWidget,
          );

          await tester.tap(
            find.byKey(const Key('restore-teacher-teacher-001')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('confirm-archive-teacher')));
          await tester.pumpAndSettle();
          expect(find.text('مؤرشف'), findsNothing);
        },
      );
    }
  });
}
