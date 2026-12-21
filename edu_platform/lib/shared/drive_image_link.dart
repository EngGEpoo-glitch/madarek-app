/// A question image the teacher keeps on Google Drive.
///
/// The teacher pastes a Drive share link; only the file id is stored on the
/// question, never the link itself. The display URL is rebuilt here from
/// that id alone, on a fixed Drive host, so a stored value can never turn
/// into an arbitrary address in a student's app, and the share link is
/// never shown to the student.
library;

final RegExp _driveFileIdPattern = RegExp(r'^[A-Za-z0-9_-]{10,128}$');

bool isDriveFileId(String? value) =>
    value != null && _driveFileIdPattern.hasMatch(value);

/// The file id inside a Drive share link, or null when the text is not one
/// this app accepts: a file link on drive.google.com over https, in any of
/// the shapes Drive's share button produces. Folder links, other hosts and
/// lookalike hosts are refused.
String? driveImageIdFromLink(String link) {
  final uri = Uri.tryParse(link.trim());
  if (uri == null || uri.scheme != 'https' || uri.host != 'drive.google.com') {
    return null;
  }
  final segments = uri.pathSegments;
  String? candidate;
  if (segments.length >= 3 && segments[0] == 'file' && segments[1] == 'd') {
    candidate = segments[2];
  } else if (segments.length == 1 &&
      (segments[0] == 'open' ||
          segments[0] == 'uc' ||
          segments[0] == 'thumbnail')) {
    candidate = uri.queryParameters['id'];
  }
  return isDriveFileId(candidate) ? candidate : null;
}

/// The direct display address for a stored id: Drive's thumbnail rendering
/// of the file, large enough to read a photographed question and zoom into
/// it. Null for anything that is not a Drive file id.
String? driveImageDisplayUrl(String? fileId) => isDriveFileId(fileId)
    ? 'https://drive.google.com/thumbnail?id=$fileId&sz=w1600'
    : null;

/// The share link as the teacher sees it again in the editor, rebuilt from
/// the stored id.
String driveImageShareUrl(String fileId) =>
    'https://drive.google.com/file/d/$fileId/view?usp=sharing';
