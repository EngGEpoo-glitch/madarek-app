import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/services/gemini_service.dart';
import '../../../support/domain/models/support_report.dart';
import '../../../support/presentation/providers/support_providers.dart';

class ChatBotPage extends ConsumerStatefulWidget {
  const ChatBotPage({
    super.key,
    required this.systemPrompt,
    required this.chatTitle,
    this.enableEscalation = false,
  });

  final String systemPrompt;
  final String chatTitle;

  /// Shows the "إبلاغ الفريق" action. The assistant can answer questions, but a
  /// problem with an account or a lesson needs a person, so the support chat
  /// hands the conversation to the team instead of pretending to fix it.
  final bool enableEscalation;

  @override
  ConsumerState<ChatBotPage> createState() => _ChatBotPageState();
}

class _ChatBotPageState extends ConsumerState<ChatBotPage> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final _messages = <_ChatMessage>[];
  late final GeminiService _gemini;
  bool _sending = false;
  bool _filing = false;

  @override
  void initState() {
    super.initState();
    _gemini = GeminiService();
    try {
      _gemini.startChat(systemPrompt: widget.systemPrompt);
    } on AppFailure catch (failure) {
      _messages.add(_ChatMessage(text: failure.message, isUser: false));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.chatTitle),
      actions: [
        if (widget.enableEscalation)
          TextButton.icon(
            onPressed: _filing ? null : _fileReport,
            icon: const Icon(Icons.support_agent_rounded, size: 19),
            label: const Text('إبلاغ الفريق'),
          ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? const Center(child: Text('اكتب رسالتك لبدء المحادثة.'))
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length + (_sending ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (_sending && index == _messages.length) {
                        return const Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                        );
                      }
                      return _MessageBubble(message: _messages[index]);
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendMessage(),
                    decoration: const InputDecoration(
                      hintText: 'اكتب رسالتك...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'إرسال',
                  onPressed: _sending ? null : _sendMessage,
                  icon: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _sendMessage() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() {
      _messages.add(_ChatMessage(text: text, isUser: true));
      _controller.clear();
      _sending = true;
    });
    _scrollToBottom();

    try {
      final response = await _gemini.sendMessage(text);
      if (!mounted) return;
      setState(
        () => _messages.add(_ChatMessage(text: response, isUser: false)),
      );
    } on AppFailure catch (failure) {
      if (!mounted) return;
      setState(
        () => _messages.add(_ChatMessage(text: failure.message, isUser: false)),
      );
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _scrollToBottom();
      }
    }
  }

  /// Sends the conversation to the team, so a problem the assistant cannot
  /// settle reaches a person instead of stopping at the chat.
  Future<void> _fileReport() async {
    final summary = await showDialog<String>(
      context: context,
      builder: (dialogContext) =>
          _ReportDialog(initialSummary: _lastUserMessage()),
    );
    if (summary == null || summary.isEmpty || !mounted) return;

    setState(() => _filing = true);
    try {
      await ref
          .read(supportRepositoryProvider)
          .fileReport(summary: summary, transcript: _transcript());
      if (!mounted) return;
      _showSnack('تم إرسال البلاغ للفريق. سنتابع المشكلة من جهتنا.');
    } on AppFailure catch (failure) {
      if (!mounted) return;
      _showSnack(failure.message);
    } catch (_) {
      if (!mounted) return;
      _showSnack('تعذر إرسال البلاغ. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _filing = false);
    }
  }

  String _lastUserMessage() {
    for (final message in _messages.reversed) {
      if (message.isUser) return message.text;
    }
    return '';
  }

  List<SupportMessage> _transcript() {
    final recent = _messages.length > 100
        ? _messages.sublist(_messages.length - 100)
        : _messages;
    return recent
        .map(
          (message) =>
              SupportMessage(fromUser: message.isUser, text: message.text),
        )
        .toList(growable: false);
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }
}

/// Asks for the one line the team needs, already holding what the student
/// typed so they do not have to write it twice.
class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.initialSummary});

  final String initialSummary;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialSummary);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('إبلاغ الفريق'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'سيصل البلاغ لفريق مدارك مع آخر رسائل هذه المحادثة.',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _controller,
          autofocus: true,
          minLines: 2,
          maxLines: 4,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'المشكلة باختصار',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: _controller.text.trim().isEmpty
            ? null
            : () => Navigator.of(context).pop(_controller.text.trim()),
        child: const Text('إرسال البلاغ'),
      ),
    ],
  );
}

class _ChatMessage {
  const _ChatMessage({required this.text, required this.isUser});

  final String text;
  final bool isUser;
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final _ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Align(
      alignment: message.isUser
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: message.isUser
              ? colorScheme.primary
              : colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          message.text,
          style: TextStyle(
            color: message.isUser
                ? colorScheme.onPrimary
                : colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
