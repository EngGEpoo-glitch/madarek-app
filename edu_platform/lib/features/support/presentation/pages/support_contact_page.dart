import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/borhan_theme.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/widgets/app_message.dart';
import '../../../legal/presentation/pages/privacy_policy_page.dart';
import '../providers/support_providers.dart';

/// Support without an assistant: the answers we already know, a report that
/// reaches the team, and an address that reaches a person.
///
/// The assistant that used to answer here called a paid model on every message,
/// so it was removed. Nothing on this screen talks to a model: the answers are
/// written text, the report goes into the database the team already reads, and
/// the last step is the owner's own mailbox.
class SupportContactPage extends ConsumerStatefulWidget {
  const SupportContactPage({super.key});

  @override
  ConsumerState<SupportContactPage> createState() => _SupportContactPageState();
}

class _SupportContactPageState extends ConsumerState<SupportContactPage> {
  final _summaryController = TextEditingController();
  bool _filing = false;

  static const _questions = <(String, String)>[
    (
      'مش قادر أدخل بحسابي',
      'الدخول بكود التفعيل اللي المدرس أعطاه لك. لو الكود ضاع، اطلب من المدرس أو '
          'الأدمن كود جديد، أو ابعت لنا من البريد اللي تحت واذكر اسمك ورقم الطالب.',
    ),
    (
      'المحاضرات مش بتفتح',
      'لو ظهرت لك رسالة إن الباقة انتهت، فالباقة محتاجة تجديد بكود من المدرس. '
          'المحاضرات اللي فتحتها قبل كده تفضل متاحة.',
    ),
    (
      'درجاتي مش ظاهرة',
      'الاختبار والواجب بيتصححوا عند المدرس، والدرجة تظهر بعد التصحيح. '
          'الكويز التدريبي بيتحسب على جهازك ومش بيدخل في المجموع.',
    ),
    (
      'عايز أحذف حسابي',
      'الحذف من داخل التطبيق: حسابي ← حذف حسابي. ولو مش قادر تدخل، '
          'ابعت من بريدك واذكر اسمك ورقم الطالب.',
    ),
  ];

  @override
  void dispose() {
    _summaryController.dispose();
    super.dispose();
  }

  Future<void> _fileReport() async {
    final summary = _summaryController.text.trim();
    if (summary.length < 3) {
      _show('اكتب المشكلة في سطرين الأول.');
      return;
    }
    setState(() => _filing = true);
    try {
      await ref
          .read(supportRepositoryProvider)
          .fileReport(summary: summary, transcript: const []);
      if (!mounted) return;
      _summaryController.clear();
      _show('تم إرسال البلاغ للفريق. سنتابع المشكلة من جهتنا.');
    } on AppFailure catch (failure) {
      if (!mounted) return;
      _show(failure.message);
    } catch (_) {
      if (!mounted) return;
      _show('تعذر إرسال البلاغ. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _filing = false);
    }
  }

  Future<void> _sendMail() async {
    final uri = Uri(
      scheme: 'mailto',
      path: privacyContactEmail,
      query: 'subject=${Uri.encodeComponent('مشكلة في تطبيق برهان')}',
    );
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!mounted) return;
    if (!opened) {
      // The address is on screen, so a phone without a mail app can still copy
      // it instead of being left with a button that did nothing.
      _show('مفيش تطبيق بريد على الجهاز. الإيميل: $privacyContactEmail');
    }
  }

  void _show(String message) => showAppMessage(context, message);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الدعم الفني')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            const Text(
              'أسئلة متكررة',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            for (final (question, answer) in _questions)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ExpansionTile(
                  title: Text(
                    question,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  expandedCrossAxisAlignment: CrossAxisAlignment.start,
                  children: [Text(answer)],
                ),
              ),
            const SizedBox(height: 18),
            const Text(
              'لسه عندك مشكلة؟',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'اكتب المشكلة هنا وابعت بلاغ، والفريق بيشوفه من لوحة الدعم.',
              style: TextStyle(color: BorhanColors.of(context).muted),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('support-summary'),
              controller: _summaryController,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'وصف المشكلة',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('file-support-report'),
              onPressed: _filing ? null : _fileReport,
              icon: _filing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
              label: Text(_filing ? 'جارٍ الإرسال...' : 'إرسال البلاغ'),
            ),
            const SizedBox(height: 18),
            const Text(
              'أو كلّمنا على البريد',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const SelectableText(
              privacyContactEmail,
              textDirection: TextDirection.ltr,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const Key('support-email'),
              onPressed: _sendMail,
              icon: const Icon(Icons.alternate_email_rounded),
              label: const Text('افتح تطبيق البريد'),
            ),
          ],
        ),
      ),
    );
  }
}
