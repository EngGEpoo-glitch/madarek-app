import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/unavailable_feature_page.dart';

/// The tutor, opened from one lecture.
///
/// The screen is kept so the button that opens it still leads somewhere that
/// explains itself, but it does not answer: the assistant behind it needs a
/// paid service that is not part of the demo, so it says it is unavailable
/// rather than showing a box that cannot reply.
class LectureTutorPage extends StatelessWidget {
  const LectureTutorPage({super.key, required this.lectureId});

  final String lectureId;

  @override
  Widget build(BuildContext context) => const UnavailableFeaturePage(
    title: 'اسأل المدرس الذكي',
    note: 'المساعد الذكي مش متاح حاليًا. اسأل المدرس نفسه أو الدعم الفني.',
  );
}
