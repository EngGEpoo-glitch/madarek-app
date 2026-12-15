class LectureFile {
  const LectureFile({
    required this.id,
    required this.name,
    required this.size,
    required this.storagePath,
    this.url,
  });

  final String id;
  final String name;
  final int size;

  /// Where the bytes live when the teacher uploaded them. Empty for a link.
  final String storagePath;

  /// A link the teacher already keeps elsewhere (Drive, say). When this is set
  /// nothing was uploaded and Storage is not involved: the tile opens the link.
  final String? url;

  bool get isLink => url != null && url!.isNotEmpty;
}
