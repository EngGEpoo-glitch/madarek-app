// A question image from Google Drive (batch 5): the teacher pastes a share
// link in create/edit with an instant preview and the sharing warning, only
// the file id is stored, and the student sees the picture above the choices
// with in-app zoom only — no link text, no download, no share, no
// long-press save — plus a clear reloadable fallback when it cannot load.
// The question text is optional beside an image. Everybody is invented and
// the image bytes are the app's own brand mark served by a fake client.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:madarek/core/providers/lecture_content_provider.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/exam/data/exam_exit_repository.dart';
import 'package:madarek/features/exam/data/exam_start_repository.dart';
import 'package:madarek/features/exam/data/secure_screen.dart';
import 'package:madarek/features/lecture/data/repositories/mock_lecture_content_repository.dart';
import 'package:madarek/features/lecture/presentation/pages/create_quiz_page.dart';
import 'package:madarek/features/lecture/presentation/pages/take_quiz_page.dart';
import 'package:madarek/features/lecture/presentation/widgets/question_image.dart';
import 'package:madarek/shared/drive_image_link.dart';
import 'package:madarek/shared/models/lecture_quiz.dart';

const _imageId = '1AbC_dEfGhIjKlMnOpQrStUvWxYz0123';
const _shareLink = 'https://drive.google.com/file/d/$_imageId/view?usp=sharing';

class _ImageRepository extends MockLectureContentRepository {
  List<QuizQuestion>? createdQuestions;

  @override
  Future<LectureQuiz> getQuiz(String quizId) async => const LectureQuiz(
    id: 'quiz-1',
    lectureId: 'lecture-1',
    teacherId: 'teacher-001',
    title: 'كويز بالصورة',
    type: QuizType.quiz,
    timeLimitMinutes: 0,
    randomizeQuestions: false,
    totalScore: 5,
    questions: [
      QuizQuestion(
        id: 'q1',
        text: '',
        type: QuizQuestionType.multipleChoice,
        options: ['الخلية', 'النسيج'],
        correctAnswer: 'الخلية',
        points: 5,
        imageDriveId: _imageId,
      ),
    ],
  );

  @override
  Future<LectureQuiz> createQuiz({
    required String lectureId,
    required String title,
    required QuizType type,
    required int timeLimitMinutes,
    required bool randomizeQuestions,
    required List<QuizQuestion> questions,
    int? perQuestionSeconds,
    DateTime? dueAt,
    int? maxAttempts,
    bool? preventBack,
  }) async {
    createdQuestions = questions;
    return getQuiz('quiz-1');
  }
}

class _FakeHeaders extends Fake implements HttpHeaders {
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {}
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {}
}

class _FakeResponse extends Stream<List<int>> implements HttpClientResponse {
  _FakeResponse(this._bytes, this.statusCode);

  final List<int> _bytes;

  @override
  final int statusCode;

  @override
  int get contentLength => _bytes.length;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream.fromIterable([_bytes]).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRequest extends Fake implements HttpClientRequest {
  _FakeRequest(this._bytes, this._statusCode);

  final List<int> _bytes;
  final int _statusCode;

  @override
  HttpHeaders get headers => _FakeHeaders();

  @override
  Future<HttpClientResponse> close() async =>
      _FakeResponse(_bytes, _statusCode);
}

class _FakeHttpClient extends Fake implements HttpClient {
  _FakeHttpClient(this._bytes, this._statusCode);

  final List<int> _bytes;
  final int _statusCode;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _FakeRequest(_bytes, _statusCode);
}

Future<void> _serveImage(WidgetTester tester, {int statusCode = 200}) async {
  final bytes = await tester.runAsync(() async {
    final data = await rootBundle.load('assets/brand/mark.png');
    return data.buffer.asUint8List();
  });
  // Each test serves its own answer for the same address; a cached image
  // from the last test would hide the failure state this one is checking.
  PaintingBinding.instance.imageCache.clear();
  PaintingBinding.instance.imageCache.clearLiveImages();
  debugNetworkImageHttpClientProvider = () =>
      _FakeHttpClient(bytes!, statusCode);
  addTearDown(() => debugNetworkImageHttpClientProvider = null);
}

/// Image decoding finishes on the real event loop, outside the fake clock
/// pumpAndSettle runs on; without this the loading spinner never settles.
Future<void> _pumpImage(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 150)),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

Widget _app(_ImageRepository repository, Widget home, ThemeMode mode) =>
    ProviderScope(
      overrides: [
        lectureContentRepositoryProvider.overrideWithValue(repository),
        examStartRepositoryProvider.overrideWithValue(
          InMemoryExamStartRepository(startedAt: DateTime.now()),
        ),
        examExitRepositoryProvider.overrideWithValue(
          InMemoryExamExitRepository(),
        ),
        secureScreenProvider.overrideWithValue(const NoopSecureScreen()),
      ],
      child: MaterialApp(
        theme: BorhanTheme.light,
        darkTheme: BorhanTheme.dark,
        themeMode: mode,
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: home,
      ),
    );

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
  group('Drive link conversion', () {
    test('share links in every Drive shape give the file id', () {
      for (final link in [
        _shareLink,
        'https://drive.google.com/file/d/$_imageId/view',
        'https://drive.google.com/file/d/$_imageId',
        'https://drive.google.com/open?id=$_imageId',
        'https://drive.google.com/uc?id=$_imageId&export=view',
        'https://drive.google.com/thumbnail?id=$_imageId&sz=w800',
      ]) {
        expect(driveImageIdFromLink(link), _imageId, reason: link);
      }
      expect(
        driveImageDisplayUrl(_imageId),
        'https://drive.google.com/thumbnail?id=$_imageId&sz=w1600',
      );
    });

    test('folders, other hosts and lookalikes are refused', () {
      for (final link in [
        'https://drive.google.com/drive/folders/$_imageId',
        'https://drive.google.com.evil.example/file/d/$_imageId/view',
        'https://example.com/file/d/$_imageId/view',
        'http://drive.google.com/file/d/$_imageId/view',
        'https://drive.google.com/file/d/short/view',
        'not a link',
        '',
      ]) {
        expect(driveImageIdFromLink(link), isNull, reason: link);
      }
    });

    test('only the id is stored, and a bad stored value is dropped', () {
      const question = QuizQuestion(
        id: 'q1',
        text: '',
        type: QuizQuestionType.multipleChoice,
        options: ['أ', 'ب'],
        correctAnswer: 'أ',
        points: 1,
        imageDriveId: _imageId,
      );
      expect(question.toPublicJson()['imageDriveId'], _imageId);
      expect(question.toPublicJson().toString(), isNot(contains('http')));
      final tampered = QuizQuestion.fromJson({
        'id': 'q1',
        'text': '',
        'type': 'multipleChoice',
        'options': ['أ', 'ب'],
        'points': 1,
        'imageDriveId': 'https://evil.example/x.png',
      });
      expect(tampered.hasImage, isFalse);
      expect(tampered.imageDisplayUrl, isNull);
    });
  });

  testWidgets('student sees the image above the choices, view-only', (
    tester,
  ) async {
    await _serveImage(tester);
    await tester.pumpWidget(
      _app(
        _ImageRepository(),
        const TakeQuizPage(quizId: 'quiz-1'),
        ThemeMode.light,
      ),
    );
    await _pumpImage(tester);

    expect(find.byType(QuestionImage), findsOneWidget);
    final imageY = tester.getTopLeft(find.byType(QuestionImage)).dy;
    final optionY = tester.getTopLeft(find.text('الخلية')).dy;
    expect(imageY, lessThan(optionY));
    expect(find.textContaining('drive.google.com'), findsNothing);
    expect(find.textContaining(_imageId), findsNothing);

    await tester.longPress(find.byKey(const Key('question-image')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('question-image-zoom')), findsNothing);

    await tester.tap(find.byKey(const Key('question-image')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('question-image-zoom')), findsOneWidget);
    expect(find.byIcon(Icons.download_rounded), findsNothing);
    expect(find.byIcon(Icons.share_rounded), findsNothing);
    expect(find.textContaining('drive.google.com'), findsNothing);
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('question-image-zoom')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('an image that cannot load offers a clear reload', (
    tester,
  ) async {
    await _serveImage(tester, statusCode: 404);
    await tester.pumpWidget(
      _app(
        _ImageRepository(),
        const TakeQuizPage(quizId: 'quiz-1'),
        ThemeMode.light,
      ),
    );
    await _pumpImage(tester);

    expect(find.byKey(const Key('question-image-error')), findsOneWidget);
    expect(find.text('الصورة ما حملتش.'), findsOneWidget);
    expect(find.textContaining('drive.google.com'), findsNothing);
    await tester.tap(find.byKey(const Key('question-image-reload')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('question-image-error')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('teacher pastes a link, previews it, text stays optional', (
    tester,
  ) async {
    await _serveImage(tester);
    final repository = _ImageRepository();
    await tester.pumpWidget(
      _app(
        repository,
        const CreateQuizPage(lectureId: 'lecture-1'),
        ThemeMode.light,
      ),
    );
    await tester.pumpAndSettle();
    // The type cards make the form taller than one screen; a tall
    // viewport builds all of it.
    tester.view.physicalSize = const Size(1440, 7200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();

    expect(find.textContaining('أي حد معاه اللينك'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'كويز بالصورة');
    await tester.ensureVisible(find.byKey(const Key('question-image-link-0')));
    await tester.enterText(
      find.byKey(const Key('question-image-link-0')),
      _shareLink,
    );
    await _pumpImage(tester);
    expect(find.byType(QuestionImage), findsOneWidget);

    final optionsField = find.ancestor(
      of: find.text('الخيارات (كل خيار في سطر)'),
      matching: find.byType(TextField),
    );
    final answerField = find.ancestor(
      of: find.text('الإجابة الصحيحة'),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(optionsField);
    await tester.enterText(optionsField, 'الخلية\nالنسيج');
    await tester.ensureVisible(answerField);
    await tester.enterText(answerField, 'الخلية');
    await tester.ensureVisible(find.text('حفظ الاختبار'));
    await tester.tap(find.text('حفظ الاختبار'));
    await tester.pumpAndSettle();

    expect(repository.createdQuestions, isNotNull);
    expect(repository.createdQuestions!.single.text, isEmpty);
    expect(repository.createdQuestions!.single.imageDriveId, _imageId);
  });

  for (final (suffix, mode) in [
    ('light', ThemeMode.light),
    ('dark', ThemeMode.dark),
  ]) {
    testWidgets('goldens: question image, $suffix', (tester) async {
      await _loadCairo();
      await _serveImage(tester);
      tester.view.physicalSize = const Size(1080, 2160);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _app(_ImageRepository(), const TakeQuizPage(quizId: 'quiz-1'), mode),
      );
      await _pumpImage(tester);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/18_question_image_$suffix.png'),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }
}
