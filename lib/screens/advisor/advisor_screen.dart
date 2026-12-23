import 'package:flutter/material.dart';

import '../../services/ai_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/widgets.dart';
import 'answer_view.dart';
import 'checked_line.dart';

/// Ask: free-form money questions answered by Claude,
/// grounded in real data two ways — a standing-context snapshot built once
/// when this screen opens, and six read-only tools executed against the
/// user's own RLS-scoped session. Read-only by construction; history is
/// in-memory for this session only.
class AdvisorScreen extends StatefulWidget {
  const AdvisorScreen({super.key});

  @override
  State<AdvisorScreen> createState() => _AdvisorScreenState();
}

class _ChatMessage {
  final bool isUser;
  final String text;

  /// What the answer looked up, or null.
  final String? checked;
  const _ChatMessage(this.text, {this.isUser = false, this.checked});
}

class _AdvisorScreenState extends State<AdvisorScreen> {
  static const _suggestions = ['What’s due soon?', 'How’s my month?'];

  final _input = TextEditingController();
  final _scroll = ScrollController();

  late Future<String?> _prompt;
  final List<_ChatMessage> _messages = [];
  List<Map<String, dynamic>> _apiHistory = [];
  bool _sending = false;

  /// The last question got no answer.
  bool _failed = false;

  /// Why it can't be answered at all: today's limit, or the demo.
  String? _unavailable;

  @override
  void initState() {
    super.initState();
    _prompt = AIService.instance.buildAdvisorSystemPrompt();
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _send([String? suggestion]) {
    final text = (suggestion ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    if (suggestion == null) _input.clear();
    // An unanswered question never reached the history, so it goes.
    if (_failed) _messages.removeLast();
    _messages.add(_ChatMessage(text, isUser: true));
    _ask(text);
  }

  Future<void> _ask(String question) async {
    setState(() {
      _sending = true;
      _failed = false;
      _unavailable = null;
    });
    _scrollToEnd();

    final sent = [
      ..._apiHistory,
      {'role': 'user', 'content': question},
    ];
    AdvisorReply? reply;
    final prompt = await _prompt;
    if (!mounted) return;
    if (prompt == null) {
      _prompt = AIService.instance.buildAdvisorSystemPrompt();
    } else {
      try {
        reply = await AIService.instance
            .chat(systemPrompt: prompt, messages: sent);
      } on AiUnavailable catch (e) {
        _unavailable = e.message;
      }
      if (!mounted) return;
    }

    setState(() {
      _sending = false;
      if (reply == null) {
        _failed = true;
      } else {
        _apiHistory = reply.history;
        _messages.add(_ChatMessage(reply.text,
            checked: checkedLine(reply.history.skip(sent.length))));
      }
    });
    _scrollToEnd();
  }

  Future<void> _clear() async {
    if (_messages.isEmpty || _sending) return;
    final yes = await confirmSheet(context,
        title: 'Clear this chat?',
        message: 'The questions and answers on this screen are removed. '
            'Your entries don’t change.',
        action: 'Clear chat');
    if (!yes || !mounted) return;
    setState(() {
      _messages.clear();
      _apiHistory = [];
      _failed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'Ask',
      controller: _scroll,
      actions: [
        AppIconButton(Icons.delete_sweep_outlined,
            label: 'Clear chat', onTap: _clear),
      ],
      bottomBar: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_sending) ...[
            ChipWrap(children: [
              for (final s in _suggestions) AppChip(s, onTap: () => _send(s)),
            ]),
            const SizedBox(height: 8),
          ],
          Semantics(
            label: 'Question',
            child: AppTextField(
              controller: _input,
              hint: 'Ask about your money',
              minLines: 1,
              maxLines: 4,
              keyboardType: TextInputType.text,
              capitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              trailing: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: AppIconButton(Icons.arrow_upward_rounded,
                    label: 'Send',
                    color: _sending ? AppColors.muted : AppColors.accent,
                    onTap: _sending ? null : _send),
              ),
            ),
          ),
        ],
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
          child: Text(
            'Answers come from your own entries. Ask can read them but never change them.',
            textAlign: TextAlign.center,
            style: AppText.small,
          ),
        ),
        for (final m in _messages) ...[
          const SizedBox(height: 20),
          if (m.isUser)
            _Question(m.text)
          else ...[
            AnswerView(m.text),
            if (m.checked != null) ...[
              const SizedBox(height: 12),
              Text(m.checked!, style: AppText.small),
            ],
          ],
        ],
        if (_sending) ...[
          const SizedBox(height: 20),
          Semantics(
              liveRegion: true,
              child: const Text('Checking your entries',
                  style: AppText.small)),
        ],
        if (_failed) ...[
          const SizedBox(height: 20),
          InlineNote(_unavailable ??
              'Couldn’t get an answer. Check your connection.'),
          if (_unavailable == null) Align(
            alignment: Alignment.centerLeft,
            child: TextLink('Try again',
                onTap: () => _ask(_messages.last.text)),
          ),
        ],
      ],
    );
  }
}

class _Question extends StatelessWidget {
  final String text;
  const _Question(this.text);

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            color: AppColors.raised,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(AppRadius.card),
              topRight: Radius.circular(AppRadius.card),
              bottomLeft: Radius.circular(AppRadius.card),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(text, style: AppText.body),
        ),
      );
}
