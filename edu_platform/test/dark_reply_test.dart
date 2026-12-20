import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:madarek/core/data/paged_result.dart';
import 'package:madarek/core/providers/lecture_provider.dart';
import 'package:madarek/core/providers/repository_providers.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/auth/data/repositories/mock_auth_repository.dart';
import 'package:madarek/features/questions/domain/models/student_question.dart';
import 'package:madarek/features/questions/domain/repositories/questions_repository.dart';
import 'package:madarek/features/questions/presentation/pages/teacher_questions_page.dart';
import 'package:madarek/features/questions/presentation/providers/questions_providers.dart';
import 'package:madarek/features/reports/presentation/providers/parent_reports_providers.dart';

class _FakeQuestions implements QuestionsRepository {
  @override
  Future<List<StudentQuestion>> teacherQuestions() async => [
    StudentQuestion(
      id: 'q1',
      lectureId: 'lecture-1',
      studentId: 'student-1',
      message: 'مش فاهم الجزء الثاني',
      status: 'answered',
      answer: 'الشرح في الدقيقة 12، ركّز على المثال الثاني',
      createdAt: DateTime(2026, 12, 6, 10, 30),
    ),
  ];

  @override
  Future<PagedResult<StudentQuestion>> teacherQuestionsPage({
    StudentQuestion? after,
    int limit = 20,
  }) async => PagedResult<StudentQuestion>(
    items: await teacherQuestions(),
    hasMore: false,
  );

  @override
  Future<void> answer(String questionId, String answer) async {}
}

Widget _host(ThemeData theme) => ProviderScope(
  overrides: [
    authRepositoryProvider.overrideWithValue(MockAuthRepository()),
    questionsRepositoryProvider.overrideWithValue(_FakeQuestions()),
    lecturesProvider.overrideWith((ref) async => const []),
    teacherStudentsProvider.overrideWith((ref) async => const []),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const TeacherQuestionsPage(),
  ),
);

/// Goldens must draw with the app's Cairo font and real icons, not the test
/// font, or Arabic text measures wider than it does on a phone.
Future<void> _loadCairo() async {
  final loader = FontLoader('Cairo');
  for (final weight in [
    'Cairo-Regular',
    'Cairo-SemiBold',
    'Cairo-Bold',
    'Cairo-ExtraBold',
    'Cairo-Black',
  ]) {
    loader.addFont(rootBundle.load('assets/fonts/$weight.ttf'));
  }
  await loader.load();
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT'] ?? '/tmp/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
    await iconLoader.load();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _loadCairo();
  });
  for (final (name, theme, tokens) in [
    ('light', BorhanTheme.light, BorhanColors.light),
    ('dark', BorhanTheme.dark, BorhanColors.dark),
  ]) {
    testWidgets('the teacher reply is readable in $name mode', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_host(theme));
      await tester.pumpAndSettle();

      final reply = find.byKey(const Key('teacher-reply'));
      expect(reply, findsOneWidget);
      // The surface is the theme token, never the old fixed pale tint, and
      // the text on it is the theme ink: readable in both modes.
      final container = tester.widget<Container>(reply);
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, tokens.blueSoft);
      expect(decoration.color, isNot(const Color(0xFFF1EFFE)));
      final text = tester.widget<Text>(
        find.descendant(of: reply, matching: find.byType(Text)),
      );
      expect(text.style?.color, tokens.ink);

      await expectLater(
        find.byType(TeacherQuestionsPage),
        matchesGoldenFile('goldens/teacher_reply_$name.png'),
      );
    });
  }
}
