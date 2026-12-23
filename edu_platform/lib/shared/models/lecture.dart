class Lecture {
  const Lecture({
    required this.id,
    required this.title,
    this.teacherId = '',
    this.grade = 0,
    this.sequence = 0,
    this.previousLectureId,
    this.videoUrl,
    this.hasQuiz = false,
    this.assessmentTypes = const [],
    this.createdAt,
  });

  factory Lecture.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final title = json['title'];
    if (id is! String || title is! String) {
      throw const FormatException(
        'Lecture JSON must include string id and title.',
      );
    }

    final grade = json['grade'];
    final sequence = json['sequence'];
    final teacherId = json['teacherId'];
    final previousLectureId = json['previousLectureId'];
    final videoUrl = json['videoUrl'];
    final createdAtValue = json['createdAt'];
    final createdAt = createdAtValue is DateTime
        ? createdAtValue
        : createdAtValue is String
        ? DateTime.tryParse(createdAtValue)
        : null;

    return Lecture(
      id: id,
      title: title,
      teacherId: teacherId is String ? teacherId : '',
      grade: grade is num ? grade.toInt() : 0,
      sequence: sequence is num ? sequence.toInt() : 0,
      previousLectureId: previousLectureId is String ? previousLectureId : null,
      videoUrl: videoUrl is String ? videoUrl : null,
      hasQuiz: json['hasQuiz'] == true,
      assessmentTypes: json['assessmentTypes'] is List
          ? [
              for (final t in json['assessmentTypes'] as List)
                if (t is String) t,
            ]
          : const [],
      createdAt: createdAt,
    );
  }

  final String id;
  final String title;
  final String teacherId;
  final int grade;
  final int sequence;
  final String? previousLectureId;
  final String? videoUrl;

  /// Denormalized when the teacher creates a quiz, so the rules and the
  /// dashboard know the next lecture is gated by that quiz, not the video.
  final bool hasQuiz;

  /// Denormalized assessment kinds on this lecture ('quiz'/'homework'/
  /// 'exam') so the student list can badge and filter by type without
  /// reading every quiz. Old lectures may not carry it yet.
  final List<String> assessmentTypes;
  final DateTime? createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'teacherId': teacherId,
    'grade': grade,
    'sequence': sequence,
    'previousLectureId': previousLectureId,
    'videoUrl': videoUrl,
    'hasQuiz': hasQuiz,
    'assessmentTypes': assessmentTypes,
    'createdAt': createdAt?.toIso8601String(),
  };
}
