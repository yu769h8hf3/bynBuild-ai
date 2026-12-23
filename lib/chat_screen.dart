import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ai_service.dart';
import 'models.dart';
import 'settings_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.settings,
    required this.conversations,
    required this.activeConversationId,
    required this.onSettingsChanged,
    required this.onConversationsChanged,
    required this.onSelectConversation,
    required this.onNewConversation,
    required this.onDeleteConversation,
    required this.onClearAllConversations,
  });

  final BotSettings settings;
  final List<Conversation> conversations;
  final String activeConversationId;
  final Future<void> Function(BotSettings settings) onSettingsChanged;
  final Future<void> Function() onConversationsChanged;
  final void Function(String id) onSelectConversation;
  final VoidCallback onNewConversation;
  final void Function(String id) onDeleteConversation;
  final VoidCallback onClearAllConversations;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final AiService _aiService = AiService();
  bool _isSending = false;

  static const List<String> _suggestions = [
    'لخّص لي هذا الموضوع باختصار',
    'اكتب رسالة بريد إلكتروني رسمية',
    'ساعدني في تنظيم جدول يومي',
    'اشرح فكرة برمجية بأسلوب بسيط',
  ];

  Conversation get _activeConversation => widget.conversations.firstWhere(
        (c) => c.id == widget.activeConversationId,
        orElse: () => widget.conversations.first,
      );

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          initialSettings: widget.settings,
          onSave: widget.onSettingsChanged,
        ),
      ),
    );
  }

  Future<void> _sendText([String? preset]) async {
    final text = (preset ?? _inputController.text).trim();
    if (text.isEmpty || _isSending) return;

    if (!widget.settings.hasApiKey) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('أضف مفتاح API من الإعدادات للبدء.'),
          action: SnackBarAction(
            label: 'الإعدادات',
            onPressed: _openSettings,
          ),
        ),
      );
      return;
    }

    final conversation = _activeConversation;
    final userMessage = ChatMessage(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      role: 'user',
      content: text,
      timestamp: DateTime.now(),
    );

    setState(() {
      if (conversation.messages.isEmpty) {
        conversation.title = text.length > 32 ? '${text.substring(0, 32)}...' : text;
      }
      conversation.messages.add(userMessage);
      conversation.updatedAt = DateTime.now();
      _inputController.clear();
      _isSending = true;
    });

    await widget.onConversationsChanged();
    _scrollToBottom();
    await _requestReply(conversation);
  }

  Future<void> _retryLastMessage() async {
    if (_isSending) return;
    final conversation = _activeConversation;
    if (conversation.messages.isEmpty) return;

    setState(() {
      if (conversation.messages.last.isError) {
        conversation.messages.removeLast();
      } else if (!conversation.messages.last.isUser) {
        conversation.messages.removeLast();
      }
      _isSending = true;
    });

    await widget.onConversationsChanged();
    _scrollToBottom();
    await _requestReply(conversation);
  }

  Future<void> _requestReply(Conversation conversation) async {
    try {
      final reply = await _aiService.sendMessage(
        settings: widget.settings,
        history: conversation.messages,
      );
      if (!mounted) return;
      setState(() {
        conversation.messages.add(
          ChatMessage(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            role: 'assistant',
            content: reply,
            timestamp: DateTime.now(),
          ),
        );
        conversation.updatedAt = DateTime.now();
      });
    } on AiServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        conversation.messages.add(
          ChatMessage(
            id: DateTime.now().microsecondsSinceEpoch.toString(),
            role: 'assistant',
            content: e.message,
            timestamp: DateTime.now(),
            isError: true,
          ),
        );
        conversation.updatedAt = DateTime.now();
      });
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
      await widget.onConversationsChanged();
      _scrollToBottom();
    }
  }

  Future<void> _copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم النسخ إلى الحافظة'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف جميع المحادثات'),
        content: const Text('هل تريد حذف كل المحادثات المحفوظة نهائيًا؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('حذف الكل'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      widget.onClearAllConversations();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final conversation = _activeConversation;
    final messages = conversation.messages;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              conversation.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              widget.settings.model,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
              textDirection: TextDirection.ltr,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'محادثة جديدة',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: _isSending ? null : widget.onNewConversation,
          ),
          IconButton(
            tooltip: 'الإعدادات',
            icon: const Icon(Icons.settings_outlined),
            onPressed: _openSettings,
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Icon(Icons.smart_toy_outlined, color: scheme.primary),
                    const SizedBox(width: 8),
                    Text(
                      'المحادثات',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'حذف الكل',
                      icon: const Icon(Icons.delete_sweep_outlined),
                      onPressed: widget.conversations.isEmpty ? null : _confirmClearAll,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onNewConversation();
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('محادثة جديدة'),
                  ),
                ),
              ),
              const Divider(),
              Expanded(
                child: ListView.builder(
                  itemCount: widget.conversations.length,
                  itemBuilder: (ctx, index) {
                    final item = widget.conversations[index];
                    final selected = item.id == widget.activeConversationId;
                    return ListTile(
                      selected: selected,
                      leading: const Icon(Icons.chat_bubble_outline),
                      title: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text('${item.messages.length} رسالة'),
                      onTap: () {
                        Navigator.of(ctx).pop();
                        widget.onSelectConversation(item.id);
                      },
                      trailing: IconButton(
                        tooltip: 'حذف المحادثة',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => widget.onDeleteConversation(item.id),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      body: Column(
        children: [
          if (!widget.settings.hasApiKey)
            MaterialBanner(
              content: const Text(
                'لم يتم إعداد مفتاح API بعد. أضفه من الإعدادات لتفعيل المحادثة.',
              ),
              leading: Icon(Icons.info_outline, color: scheme.primary),
              actions: [
                TextButton(
                  onPressed: _openSettings,
                  child: const Text('فتح الإعدادات'),
                ),
              ],
            ),
          Expanded(
            child: messages.isEmpty
                ? _EmptyState(
                    onSuggestionTap: (text) => _sendText(text),
                    suggestions: _suggestions,
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                    itemCount: messages.length + (_isSending ? 1 : 0),
                    itemBuilder: (ctx, index) {
                      if (_isSending && index == messages.length) {
                        return const _TypingIndicator();
                      }
                      final msg = messages[index];
                      final isLast = index == messages.length - 1;
                      return _MessageBubble(
                        message: msg,
                        timeText: _formatTime(msg.timestamp),
                        showRetry: isLast && !msg.isUser && !_isSending,
                        onCopy: () => _copyText(msg.content),
                        onRetry: _retryLastMessage,
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(
                  top: BorderSide(color: scheme.outlineVariant.withOpacity(0.5)),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      minLines: 1,
                      maxLines: 5,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendText(),
                      decoration: InputDecoration(
                        hintText: 'اكتب رسالتك هنا...',
                        filled: true,
                        fillColor: scheme.surfaceContainerHighest.withOpacity(0.5),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'إرسال',
                    onPressed: _isSending ? null : () => _sendText(),
                    icon: _isSending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.suggestions,
    required this.onSuggestionTap,
  });

  final List<String> suggestions;
  final void Function(String text) onSuggestionTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 34,
              backgroundColor: scheme.primaryContainer,
              child: Icon(Icons.auto_awesome, size: 34, color: scheme.primary),
            ),
            const SizedBox(height: 16),
            Text(
              'كيف أساعدك اليوم؟',
              style: Theme.of(context).textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'اطرح سؤالك أو اختر أحد الاقتراحات التالية للبدء فورًا.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: suggestions
                  .map(
                    (s) => ActionChip(
                      label: Text(s),
                      onPressed: () => onSuggestionTap(s),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 10),
            Text('جارٍ التفكير...'),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.timeText,
    required this.showRetry,
    required this.onCopy,
    required this.onRetry,
  });

  final ChatMessage message;
  final String timeText;
  final bool showRetry;
  final VoidCallback onCopy;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isUser = message.isUser;

    final bgColor = message.isError
        ? scheme.errorContainer
        : isUser
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest;
    final fgColor = message.isError
        ? scheme.onErrorContainer
        : isUser
            ? scheme.onPrimaryContainer
            : scheme.onSurface;

    return Align(
      alignment: isUser ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.84,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(16),
              topEnd: const Radius.circular(16),
              bottomStart: isUser ? const Radius.circular(16) : const Radius.circular(4),
              bottomEnd: isUser ? const Radius.circular(4) : const Radius.circular(16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _FormattedMessageContent(
                text: message.content,
                textColor: fgColor,
                onCopyCode: (code) async {
                  await Clipboard.setData(ClipboardData(text: code));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('تم نسخ الكود'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                },
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    timeText,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: fgColor.withOpacity(0.7),
                        ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: onCopy,
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(Icons.copy, size: 15, color: fgColor.withOpacity(0.75)),
                    ),
                  ),
                  if (showRetry) ...[
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: onRetry,
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(Icons.refresh, size: 16, color: fgColor.withOpacity(0.85)),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FormattedMessageContent extends StatelessWidget {
  const _FormattedMessageContent({
    required this.text,
    required this.textColor,
    required this.onCopyCode,
  });

  final String text;
  final Color textColor;
  final void Function(String code) onCopyCode;

  @override
  Widget build(BuildContext context) {
    final parts = text.split('```');
    final children = <Widget>[];
    final scheme = Theme.of(context).colorScheme;

    for (var i = 0; i < parts.length; i++) {
      final part = parts[i];
      if (part.isEmpty) continue;

      if (i.isOdd) {
        final lines = part.split('\n');
        final hasLang = lines.isNotEmpty &&
            lines.first.trim().isNotEmpty &&
            !lines.first.trim().contains(' ');
        final code = hasLang ? lines.sublist(1).join('\n').trimRight() : part.trim();
        final lang = hasLang ? lines.first.trim() : 'code';

        children.add(
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.surface.withOpacity(0.9),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      lang,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                      textDirection: TextDirection.ltr,
                    ),
                    const Spacer(),
                    InkWell(
                      onTap: () => onCopyCode(code),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.copy, size: 14, color: scheme.primary),
                          const SizedBox(width: 4),
                          Text(
                            'نسخ',
                            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                  color: scheme.primary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SelectableText(
                    code,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        children.add(
          SelectableText.rich(
            _buildInlineSpans(part.trim(), textColor),
            style: TextStyle(color: textColor, fontSize: 15, height: 1.45),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  TextSpan _buildInlineSpans(String input, Color color) {
    final regex = RegExp(r'\*\*(.+?)\*\*|`([^`]+)`');
    final spans = <InlineSpan>[];
    var start = 0;

    for (final match in regex.allMatches(input)) {
      if (match.start > start) {
        spans.add(TextSpan(text: input.substring(start, match.start)));
      }
      if (match.group(1) != null) {
        spans.add(
          TextSpan(
            text: match.group(1),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: match.group(2),
            style: TextStyle(
              fontFamily: 'monospace',
              backgroundColor: color.withOpacity(0.1),
            ),
          ),
        );
      }
      start = match.end;
    }

    if (start < input.length) {
      spans.add(TextSpan(text: input.substring(start)));
    }
    return TextSpan(children: spans);
  }
}
