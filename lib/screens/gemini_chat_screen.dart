// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../models/finance_data.dart';
import '../services/gemini_ai_service.dart';
import '../widgets/ai_response_content.dart';

class GeminiChatScreen extends StatefulWidget {
  const GeminiChatScreen({
    required this.data,
    required this.service,
    this.maskAmounts = false,
    super.key,
  });

  final FinanceData data;
  final GeminiAiService service;
  final bool maskAmounts;

  @override
  State<GeminiChatScreen> createState() => _GeminiChatScreenState();
}

class _GeminiChatScreenState extends State<GeminiChatScreen> {
  static const _suggestions = [
    'How did my spending change?',
    'What income did I record?',
    'What payments are coming up?',
    'Summarize my loans.',
  ];

  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _messages = <_ChatMessage>[
    const _ChatMessage(
      text:
          'Ask about the spending, income, loan summaries, or upcoming payments recorded in Talli.',
      fromUser: false,
    ),
  ];
  final _history = <GeminiChatTurn>[];
  bool _sending = false;

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send([String? suggestion]) async {
    final question = (suggestion ?? _messageController.text).trim();
    if (question.isEmpty || _sending) return;

    _messageController.clear();
    setState(() {
      _messages.add(_ChatMessage(text: question, fromUser: true));
      _sending = true;
    });
    _scrollToEnd();

    try {
      final reply = await widget.service.answerQuestion(
        data: widget.data,
        question: question,
        history: _history,
      );
      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage(text: reply.answer, fromUser: false));
        if (!reply.declined &&
            reply.historyQuestion != null &&
            reply.historyAnswer != null) {
          _history.add(
            GeminiChatTurn(
              question: reply.historyQuestion!,
              answer: reply.historyAnswer!,
            ),
          );
          if (_history.length > 4) _history.removeAt(0);
        }
      });
    } on GeminiAiException catch (error) {
      if (mounted) {
        setState(
          () => _messages.add(
            _ChatMessage(text: error.message, fromUser: false, isError: true),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _messages.add(
            const _ChatMessage(
              text: 'Could not reach Gemini. Check your connection and retry.',
              fromUser: false,
              isError: true,
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _sending = false);
        _scrollToEnd();
      }
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Widget _privacyNotice(BuildContext context) => Card(
        elevation: 0,
        color: Theme.of(context).colorScheme.secondaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.shield_outlined,
                color: Theme.of(context).colorScheme.onSecondaryContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Questions are limited to Talli data. Gemini receives monthly spending and income totals, anonymized loan figures, and upcoming payment amounts. Saved names, descriptions, IDs, custom categories, exact dates, attachments, and investment data are excluded. Common identifiers in questions are masked; avoid typing personal details. This chat is not saved in your ledger.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color:
                            Theme.of(context).colorScheme.onSecondaryContainer,
                        height: 1.4,
                      ),
                ),
              ),
            ],
          ),
        ),
      );

  Widget _chatBubble(BuildContext context, _ChatMessage message) {
    final colors = Theme.of(context).colorScheme;
    final bubbleColor = message.isError
        ? colors.errorContainer
        : message.fromUser
            ? colors.primary
            : colors.surfaceContainerLow;
    final textColor = message.isError
        ? colors.onErrorContainer
        : message.fromUser
            ? colors.onPrimary
            : colors.onSurface;

    return Align(
      alignment:
          message.fromUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * .84,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: bubbleColor,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(message.fromUser ? 18 : 5),
              bottomRight: Radius.circular(message.fromUser ? 5 : 18),
            ),
          ),
          child: message.fromUser
              ? SelectableText(
                  message.text,
                  style: TextStyle(color: textColor, height: 1.4),
                )
              : message.isError
                  ? Text(message.text, style: TextStyle(color: textColor))
                  : DefaultTextStyle(
                      style: TextStyle(color: textColor),
                      child: AiResponseContent(
                        text: widget.maskAmounts &&
                                message.text !=
                                    'Ask about the spending, income, loan summaries, or upcoming payments recorded in Talli.'
                            ? 'AI response hidden while amount masking is enabled because it may contain exact financial values.'
                            : message.text,
                      ),
                    ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Ask more')),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: _privacyNotice(context),
              ),
              Expanded(
                child: ListView.builder(
                  key: const ValueKey('gemini-chat-messages'),
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  itemCount: _messages.length + (_sending ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == _messages.length) {
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 6),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerLow,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                      );
                    }
                    return _chatBubble(context, _messages[index]);
                  },
                ),
              ),
              if (_messages.length == 1 && !_sending)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final suggestion in _suggestions)
                        ActionChip(
                          label: Text(suggestion),
                          onPressed: () => _send(suggestion),
                        ),
                    ],
                  ),
                ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('gemini-chat-input'),
                          controller: _messageController,
                          minLines: 1,
                          maxLines: 4,
                          maxLength: 500,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: const InputDecoration(
                            hintText: 'Ask about your Talli data…',
                            counterText: '',
                            border: OutlineInputBorder(
                              borderRadius:
                                  BorderRadius.all(Radius.circular(22)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filled(
                        key: const ValueKey('gemini-chat-send'),
                        tooltip: 'Send question',
                        onPressed: _sending ? null : () => _send(),
                        icon: const Icon(Icons.arrow_upward_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

class _ChatMessage {
  const _ChatMessage({
    required this.text,
    required this.fromUser,
    this.isError = false,
  });

  final String text;
  final bool fromUser;
  final bool isError;
}
