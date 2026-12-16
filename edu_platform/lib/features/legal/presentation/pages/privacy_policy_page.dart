import 'package:material_ui/material_ui.dart';
import '../../../../core/theme/borhan_theme.dart';

/// The contact address the policy points at: where a parent or a student asks
/// about their data, or asks for the account to be deleted.
const privacyContactEmail = '852yousef123987@gmail.com';

/// The privacy policy, inside the app.
///
/// The same text lives in `docs/privacy-policy-ar.md` and on the web page in
/// `web/privacy-policy`, so a reader gets the same answer wherever they look.
class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  static const _sections = <(String, String)>[
    (
      'عن التطبيق',
      'برهان تطبيق تعليمي للمدارس والسناتر. المدرس يرفع المحاضرات والاختبارات، '
          'والطالب يشاهد المحاضرات ويؤدي الاختبارات ويشوف درجاته ونقاطه، '
          'وولي الأمر يتابع من خلال المدرس.',
    ),
    (
      'البيانات التي نجمعها',
      '١. بيانات الحساب: البريد الإلكتروني وكلمة المرور. كلمة المرور تُحفظ مشفّرة '
          'عند جوجل ولا نراها ولا نستطيع قراءتها. حساب الطالب يُنشأ بكود تفعيل يعطيه المدرس.\n\n'
          '٢. بيانات الطالب: الاسم، الصف، المدرس المسؤول، رقم هاتف ولي الأمر '
          '(يُدخله المدرس)، والنقاط والدرجات.\n\n'
          '٣. المحتوى التعليمي: المحاضرات والملفات التي يرفعها المدرس، وأسئلة الاختبارات، '
          'وإجابات الطالب، والدرجات، وعدد مرات الخروج من الاختبار.\n\n'
          '٤. مفيش محادثات ولا مساعد ذكي: مدارك مافيهوش مساعد ذكي، ومفيش أي رسالة '
          'بتكتبها بتتبعت لخدمة ذكاء اصطناعي. المدرس بيضيف محاضراته ولينكات موادّه، '
          'والطالب بيشوف محتوى مدرسه ودرجاته بس.\n\n'
          '٥. لا نجمع الموقع الجغرافي، ولا جهات الاتصال، ولا الصور أو الملفات من جهازك، '
          'ولا نستخدم أي إعلانات أو أدوات تتبّع.',
    ),
    (
      'لماذا نجمعها',
      '• لتشغيل حسابك وعرض المحاضرات والاختبارات الخاصة بصفك.\n'
          '• لتصحيح الاختبارات وحساب الدرجات والنقاط، ولإظهارها لك وللمدرس.\n'
          '• مفيش أي خدمة ذكاء اصطناعي في المسار: المحتوى اللي بتشوفه هو اللي المدرس أضافه بنفسه.',
    ),
    (
      'من يرى بياناتك',
      '• الطالب يرى بياناته ودرجاته فقط.\n'
          '• المدرس يرى بيانات طلابه ودرجاتهم فقط.\n'
          '• مدير النظام يرى بيانات المدرسة التي يديرها.\n'
          '• جوجل تخزّن البيانات عبر خدمات Firebase (تسجيل الدخول، قاعدة البيانات). '
          'لا تُستخدم بياناتك للإعلانات، ومفيش أي رسالة بتتبعت لخدمة ذكاء اصطناعي.\n'
          '• لا نبيع بياناتك ولا نشاركها مع أي جهة أخرى، إلا إذا طلبتها جهة قانونية بموجب القانون.',
    ),
    (
      'مدة الحفظ',
      'نحتفظ بالبيانات طالما الحساب موجود. لو حُذف الحساب أو طلبت حذفه، تُحذف بياناتك '
          'ودرجاتك ومحتواك، ويبقى ما يلزم للالتزامات القانونية فقط.',
    ),
    (
      'حقوقك',
      '• تطلب نسخة من بياناتك.\n'
          '• تطلب تصحيح اسمك أو بياناتك.\n'
          '• تطلب حذف حسابك وبياناتك.',
    ),
    (
      'الأطفال والطلاب',
      'التطبيق يُستخدم في المدارس، وقد يكون بعض الطلاب دون سن 18. الحساب يُنشئه المدرس '
          'أو المدرسة، وبيانات الطالب تُدار من المدرس المسؤول. لا نطلب من الطالب أي بيانات '
          'أكثر مما يحتاجه التطبيق للعمل.',
    ),
    (
      'الأمان',
      'البيانات محفوظة عند جوجل، والوصول إليها محكوم بقواعد أمان على الخادم تمنع أي طالب '
          'من رؤية بيانات طالب آخر أو تعديل درجاته. النقل بين التطبيق والخادم مشفّر.',
    ),
    (
      'تغييرات على هذه السياسة',
      'لو تغيّرت السياسة، نحدّث تاريخ آخر تحديث أعلى الصفحة، ونُعلم المستخدمين داخل التطبيق '
          'بالتغيير المهم.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('سياسة الخصوصية')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          const Text(
            'سياسة الخصوصية — تطبيق برهان',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            'آخر تحديث: 16 ديسمبر 2026',
            style: TextStyle(fontSize: 12, color: BorhanColors.of(context).muted),
          ),
          const SizedBox(height: 16),
          for (final section in _sections) ...[
            Text(
              section.$1,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              section.$2,
              style: const TextStyle(fontSize: 14, height: 1.6),
            ),
            const SizedBox(height: 18),
          ],
          Text(
            'التواصل',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'لأي من الطلبات السابقة راسل المدرس المسؤول عن حسابك، أو راسلنا على:',
            style: TextStyle(fontSize: 14, height: 1.6),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              privacyContactEmail,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
