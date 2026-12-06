import 'package:material_ui/material_ui.dart';

import '../../shared/models/lecture.dart';

class LectureList extends StatelessWidget {
  const LectureList({
    super.key,
    required this.roleLabel,
    required this.lectures,
  });

  final String roleLabel;
  final List<Lecture> lectures;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: lectures.isEmpty ? 6 : lectures.length + 5,
      itemBuilder: (context, index) {
        return switch (index) {
          0 => Text(
            'أهلًا بك في مَدارك',
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          1 => Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '$roleLabel • مداركك تبدأ من هنا',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ),
          2 => const _WelcomeCard(),
          3 => const Padding(
            padding: EdgeInsets.only(top: 24, bottom: 12),
            child: Text(
              'المحاضرات',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          4 => const SizedBox.shrink(),
          5 when lectures.isEmpty => const _EmptyLecturesView(),
          _ => _LectureCard(lecture: lectures[index - 5]),
        };
      },
    );
  }
}

class _EmptyLecturesView extends StatelessWidget {
  const _EmptyLecturesView();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36),
      child: Column(
        children: [
          Icon(
            Icons.menu_book_outlined,
            size: 42,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 10),
          const Text(
            'لا توجد محاضرات متاحة حاليًا',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'ستظهر المحاضرات هنا عند إضافتها.',
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}

class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF5144D6), Color(0xFF786EF0)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: const Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'تعلم بخطوات ثابتة',
                  style: TextStyle(color: Colors.white70),
                ),
                SizedBox(height: 6),
                Text(
                  'محاضراتك في مكان واحد',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.auto_stories_rounded, color: Colors.white, size: 38),
        ],
      ),
    );
  }
}

class _LectureCard extends StatelessWidget {
  const _LectureCard({required this.lecture});

  final Lecture lecture;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: const Color(0xFFEDEBFF),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.play_lesson_rounded,
            color: Color(0xFF5B4FE9),
          ),
        ),
        title: Text(
          lecture.title,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: const Text('أحياء • الصف الثالث الثانوي'),
        trailing: const Icon(Icons.chevron_left_rounded),
      ),
    );
  }
}
