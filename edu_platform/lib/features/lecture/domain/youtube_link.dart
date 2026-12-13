/// Reading a lecture link that points at YouTube.
///
/// The lecture link a teacher pastes is usually a watch page, not a file. The
/// app plays those in an embedded player, which needs the video id, and the id
/// is the only part of the link the player uses.
library;

final RegExp _idPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');

/// The video id in [url], or null when the link is not a YouTube video.
///
/// Handles the shapes a teacher actually pastes: `watch?v=`, `youtu.be/`,
/// `/embed/`, `/shorts/`, `/live/`, and the `m.`/`music.` hosts. A channel or
/// playlist link has no single video and returns null.
String? youtubeVideoId(String? url) {
  final raw = (url ?? '').trim();
  if (raw.isEmpty) return null;

  final uri = Uri.tryParse(raw);
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  if (host.isEmpty) return null;

  final isYoutube =
      host == 'youtu.be' ||
      host == 'youtube.com' ||
      host == 'youtube-nocookie.com' ||
      host.endsWith('.youtube.com') ||
      host.endsWith('.youtube-nocookie.com');
  if (!isYoutube) return null;

  // youtu.be/<id>
  if (host == 'youtu.be') {
    final id = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first;
    return _idPattern.hasMatch(id) ? id : null;
  }

  // /watch?v=<id>
  final queryId = uri.queryParameters['v'];
  if (queryId != null && _idPattern.hasMatch(queryId)) return queryId;

  // /embed/<id>, /shorts/<id>, /live/<id>, /v/<id>
  final segments = uri.pathSegments;
  if (segments.length >= 2) {
    const prefixes = {'embed', 'shorts', 'live', 'v'};
    if (prefixes.contains(segments.first) && _idPattern.hasMatch(segments[1])) {
      return segments[1];
    }
  }

  return null;
}

/// The page the embedded player loads. `playsinline` keeps the video in the
/// frame on a phone instead of handing it to the YouTube app, and the
/// no-cookie host is the one YouTube documents for embeds in other products.
Uri youtubeEmbedUri(String videoId) => Uri.https(
  'www.youtube-nocookie.com',
  '/embed/$videoId',
  const {'playsinline': '1', 'rel': '0', 'modestbranding': '1'},
);
