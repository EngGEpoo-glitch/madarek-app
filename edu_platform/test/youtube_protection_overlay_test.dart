// طبقة حماية مشغل يوتيوب: الدرع بيبتلع اللمس، أزرار برهان بتشتغل،
// والعلامة المائية بكود الطالب بس وبتتحرك وبتفضل في ملء الشاشة.
//
// الجولدنز: flutter test test/youtube_protection_overlay_test.dart \
//   --update-goldens   (أبيض ودارك في نفس التشغيلة)
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:madarek/core/theme/borhan_theme.dart';
import 'package:madarek/features/lecture/presentation/widgets/youtube_lecture_player.dart';
import 'package:madarek/features/lecture/presentation/widgets/youtube_protection_overlay.dart';

Future<void> _loadFonts() async {
  final cairo = FontLoader('Cairo');
  for (final weight in [
    'Cairo-Regular',
    'Cairo-SemiBold',
    'Cairo-Bold',
    'Cairo-ExtraBold',
    'Cairo-Black',
  ]) {
    cairo.addFont(rootBundle.load('assets/fonts/$weight.ttf'));
  }
  await cairo.load();
  final icons = File(
    '${Platform.environment['FLUTTER_ROOT'] ?? '/tmp/flutter'}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(icons.readAsBytesSync().buffer.asByteData()));
    await loader.load();
  }
}

class _Calls {
  int playPause = 0;
  final List<int> seeks = [];
  final List<double> fractions = [];
  int fullscreen = 0;
  final List<int> volumes = [];
  int muteToggles = 0;
}

Widget _harness(
  _Calls calls, {
  bool dark = false,
  bool isPlaying = false,
  bool isFullscreen = false,
  String watermark = 'BRHN0001',
  Duration position = const Duration(seconds: 65),
  Duration duration = const Duration(seconds: 600),
  Widget? behind,
  int volume = 70,
  bool isMuted = false,
  String? playbackQuality,
}) {
  return MaterialApp(
    theme: dark ? BorhanTheme.dark : BorhanTheme.light,
    // التطبيق عربي RTL، فالهارنس زيّه عشان الجولدن يبقى زي الجهاز.
    builder: (context, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 640,
          height: 360,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // بديل سطح الفيديو: أي لمسة توصل هنا معناها الدرع فشل.
              behind ?? const ColoredBox(color: Color(0xFF101015)),
              BorhanYoutubeOverlay(
                watermarkText: watermark,
                isPlaying: isPlaying,
                position: position,
                duration: duration,
                isFullscreen: isFullscreen,
                onPlayPause: () => calls.playPause++,
                onSeekRelative: calls.seeks.add,
                onSeekFraction: calls.fractions.add,
                onToggleFullscreen: () => calls.fullscreen++,
                volume: volume,
                isMuted: isMuted,
                playbackQuality: playbackQuality,
                onVolumeChanged: calls.volumes.add,
                onToggleMute: () => calls.muteToggles++,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('العلامة المائية بكود الطالب بس، من غير اسم', (tester) async {
    await tester.pumpWidget(_harness(_Calls()));
    expect(find.byKey(const ValueKey('borhan-yt-watermark')), findsOneWidget);
    expect(find.text('BRHN0001'), findsOneWidget);
    // اسم الطالب في بيانات الموك — ما يظهرش في الطبقة أبدًا.
    expect(find.textContaining('أحمد'), findsNothing);
  });

  testWidgets('البديل الآمن لما الكود مش متاح هو «برهان»', (tester) async {
    expect(YoutubeLecturePlayer.fallbackWatermark, 'برهان');
    await tester.pumpWidget(
      _harness(_Calls(), watermark: YoutubeLecturePlayer.fallbackWatermark),
    );
    expect(find.text('برهان'), findsOneWidget);
  });

  testWidgets('العلامة بتتحرك لمكان جديد مع الوقت', (tester) async {
    await tester.pumpWidget(_harness(_Calls()));
    final before = tester.getTopLeft(
      find.byKey(const ValueKey('borhan-yt-watermark')),
    );
    await tester.pump(BorhanYoutubeOverlay.watermarkStep);
    await tester.pump(const Duration(milliseconds: 1300));
    final after = tester.getTopLeft(
      find.byKey(const ValueKey('borhan-yt-watermark')),
    );
    expect(after, isNot(before));
  });

  testWidgets('الضغطة المطوّلة والضغطة العادية ما بيوصلوا للي ورا الطبقة', (
    tester,
  ) async {
    var behindTaps = 0;
    var behindLongPresses = 0;
    final calls = _Calls();
    await tester.pumpWidget(
      _harness(
        calls,
        isPlaying: true,
        behind: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => behindTaps++,
          onLongPress: () => behindLongPresses++,
          child: const ColoredBox(color: Color(0xFF101015)),
        ),
      ),
    );
    final shield = find.byKey(const ValueKey('borhan-yt-shield'));
    await tester.longPress(shield);
    await tester.pump();
    expect(behindLongPresses, 0);
    await tester.tap(shield);
    await tester.pump();
    expect(behindTaps, 0);
    expect(find.byKey(const ValueKey('borhan-yt-play-pause')), findsNothing);
    expect(find.byKey(const ValueKey('borhan-yt-watermark')), findsOneWidget);
    await tester.tap(shield);
    await tester.pump();
    expect(find.byKey(const ValueKey('borhan-yt-play-pause')), findsOneWidget);
    expect(behindTaps, 0);
  });

  testWidgets('أزرار برهان: تشغيل/إيقاف وتقديم وتأخير وملء شاشة', (
    tester,
  ) async {
    final calls = _Calls();
    await tester.pumpWidget(_harness(calls));
    await tester.tap(find.byKey(const ValueKey('borhan-yt-play-pause')));
    await tester.tap(find.byKey(const ValueKey('borhan-yt-forward-10')));
    await tester.tap(find.byKey(const ValueKey('borhan-yt-back-10')));
    await tester.tap(find.byKey(const ValueKey('borhan-yt-fullscreen')));
    await tester.pump();
    expect(calls.playPause, 1);
    expect(calls.seeks, [10, -10]);
    expect(calls.fullscreen, 1);
    await tester.tap(find.byKey(const ValueKey('borhan-yt-center-play')));
    expect(calls.playPause, 2);
  });

  testWidgets('شريط التقدّم بيقفز بالنقر والوقت باين', (tester) async {
    final calls = _Calls();
    await tester.pumpWidget(_harness(calls));
    expect(find.text('01:05'), findsOneWidget);
    expect(find.text('10:00'), findsOneWidget);
    final slider = find.byKey(const ValueKey('borhan-yt-progress'));
    final rect = tester.getRect(slider);
    // RTL: الشريط بيبدأ من اليمين، فالنقر عند ربع العرض من الشمال = ٧٥٪.
    await tester.tapAt(Offset(rect.left + rect.width * 0.25, rect.center.dy));
    await tester.pump();
    expect(calls.fractions, hasLength(1));
    expect(calls.fractions.single, closeTo(0.75, 0.08));
  });

  testWidgets('في ملء الشاشة: زر رجوع والعلامة لسه ظاهرة', (tester) async {
    final calls = _Calls();
    await tester.pumpWidget(
      _harness(calls, isFullscreen: true, isPlaying: true),
    );
    expect(find.byKey(const ValueKey('borhan-yt-back')), findsOneWidget);
    expect(find.byKey(const ValueKey('borhan-yt-watermark')), findsOneWidget);
    expect(find.text('BRHN0001'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('borhan-yt-back')));
    expect(calls.fullscreen, 1);
  });

  testWidgets('الأزرار بتختفي لوحدها والفيديو شغال، والعلامة لأ', (
    tester,
  ) async {
    await tester.pumpWidget(_harness(_Calls(), isPlaying: true));
    expect(find.byKey(const ValueKey('borhan-yt-play-pause')), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(const ValueKey('borhan-yt-play-pause')), findsNothing);
    expect(find.byKey(const ValueKey('borhan-yt-watermark')), findsOneWidget);
  });

  testWidgets('الترس و⋮ جوه الإطار وبيفتحوا قائمة الجودة بصراحة', (
    tester,
  ) async {
    await tester.pumpWidget(_harness(_Calls(), playbackQuality: 'hd720'));
    expect(find.byKey(const ValueKey('borhan-yt-gear')), findsOneWidget);
    expect(find.byKey(const ValueKey('borhan-yt-more')), findsOneWidget);
    expect(find.byKey(const ValueKey('borhan-yt-bar-gear')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('borhan-yt-gear')));
    await tester.pump();
    expect(find.byKey(const ValueKey('borhan-yt-settings')), findsOneWidget);
    // المختارة تلقائي، والفعلية 720p — ومفيش اختيار يدوي شكلي.
    expect(find.textContaining('تلقائي (المختارة)'), findsOneWidget);
    expect(find.textContaining('الفعلي: 720p'), findsOneWidget);
    expect(find.textContaining('ما بيوفّرش اختيار يدوي'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('borhan-yt-more')));
    await tester.pump();
    expect(find.byKey(const ValueKey('borhan-yt-settings')), findsNothing);
  });

  testWidgets('الجودة الفعلية لسه بتتحدد قبل ما يوتيوب يبلّغها', (
    tester,
  ) async {
    await tester.pumpWidget(_harness(_Calls()));
    await tester.tap(find.byKey(const ValueKey('borhan-yt-bar-gear')));
    await tester.pump();
    expect(find.textContaining('الفعلي: لسه بتتحدد'), findsOneWidget);
    expect(youtubeQualityLabel('hd1080'), '1080p');
    expect(youtubeQualityLabel('tiny'), '144p');
    expect(youtubeQualityLabel(null), 'لسه بتتحدد');
  });

  testWidgets('الصوت في الشريط: بيبدأ 70، سلايدر وكتم بيحفظ المستوى', (
    tester,
  ) async {
    final calls = _Calls();
    await tester.pumpWidget(_harness(calls));
    expect(find.text('70'), findsOneWidget);
    final slider = find.byKey(const ValueKey('borhan-yt-volume')).first;
    final rect = tester.getRect(slider);
    await tester.tapAt(Offset(rect.left + rect.width * 0.2, rect.center.dy));
    await tester.pump();
    expect(calls.volumes, isNotEmpty);
    expect(calls.volumes.last, inInclusiveRange(0, 100));
    await tester.tap(find.byKey(const ValueKey('borhan-yt-mute')).first);
    await tester.pump();
    expect(calls.muteToggles, 1);
    // مكتوم: الرقم المعروض صفر والمستوى نفسه محفوظ عند الأب.
    await tester.pumpWidget(_harness(calls, isMuted: true));
    expect(find.text('0'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('golden overlay ${dark ? 'dark' : 'light'}', (tester) async {
      await _loadFonts();
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(_harness(_Calls(), dark: dark));
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/youtube_overlay_${dark ? 'dark' : 'light'}.png',
        ),
      );
    });

    testWidgets('golden overlay settings ${dark ? 'dark' : 'light'}', (
      tester,
    ) async {
      await _loadFonts();
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _harness(_Calls(), dark: dark, playbackQuality: 'hd720'),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('borhan-yt-gear')));
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile(
          'goldens/youtube_overlay_settings_${dark ? 'dark' : 'light'}.png',
        ),
      );
    });
  }
}
