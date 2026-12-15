import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/lecture/domain/youtube_link.dart';

void main() {
  group('reading a YouTube link', () {
    test('a watch page gives its video id', () {
      expect(
        youtubeVideoId('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
      expect(
        youtubeVideoId('https://m.youtube.com/watch?v=dQw4w9WgXcQ&t=42s'),
        'dQw4w9WgXcQ',
      );
    });

    test('a short link gives its video id', () {
      expect(youtubeVideoId('https://youtu.be/dQw4w9WgXcQ'), 'dQw4w9WgXcQ');
      expect(youtubeVideoId('https://youtu.be/dQw4w9WgXcQ?t=10'), 'dQw4w9WgXcQ');
    });

    test('an embed, shorts or live link gives its video id', () {
      expect(
        youtubeVideoId('https://www.youtube.com/embed/dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
      expect(
        youtubeVideoId('https://www.youtube.com/shorts/dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
      expect(
        youtubeVideoId('https://www.youtube.com/live/dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
    });

    test('a no-cookie embed link is read the same way', () {
      expect(
        youtubeVideoId('https://www.youtube-nocookie.com/embed/dQw4w9WgXcQ'),
        'dQw4w9WgXcQ',
      );
    });

    test('a channel or playlist is not a video', () {
      expect(youtubeVideoId('https://www.youtube.com/@someone'), isNull);
      expect(
        youtubeVideoId('https://www.youtube.com/playlist?list=PL1234567890'),
        isNull,
      );
    });

    test('another host is not YouTube', () {
      expect(youtubeVideoId('https://vimeo.com/123456789'), isNull);
      expect(youtubeVideoId('https://example.com/watch?v=dQw4w9WgXcQ'), isNull);
      // A lookalike host must not pass: the host has to end with the real one.
      expect(youtubeVideoId('https://notyoutube.com/watch?v=dQw4w9WgXcQ'), isNull);
    });

    test('an empty or broken link is not a video', () {
      expect(youtubeVideoId(''), isNull);
      expect(youtubeVideoId(null), isNull);
      expect(youtubeVideoId('not a url'), isNull);
    });

    test('the embed page keeps the video inside the frame', () {
      final uri = youtubeEmbedUri('dQw4w9WgXcQ');
      expect(uri.host, 'www.youtube-nocookie.com');
      expect(uri.path, '/embed/dQw4w9WgXcQ');
      expect(uri.queryParameters['playsinline'], '1');
    });
  });
}
