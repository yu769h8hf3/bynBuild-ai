import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:uuid/uuid.dart';
import '../models.dart';
import '../services/ai_service.dart';
import '../services/file_service.dart';
import '../services/storage_service.dart';
import '../widgets/anime_avatar.dart';

class HomeShell extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final StorageService storage;

  const HomeShell({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
    required this.storage,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final AiService _ai = AiService();
  final FileService _files = FileService();
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final _uuid = const Uuid();

  int _tabIndex = 0;
  List<ChatSession> _sessions = [];
  late ChatSession _activeSession;
  AssistantMode _mode = AssistantMode.general;

  // Chat controls
  final TextEditingController _chatCtrl = TextEditingController();
  final ScrollController _chatScrollCtrl = ScrollController();
  final List<AttachmentItem> _pendingAttachments = [];
  bool _sending = false;

  // Voice & Anime controls
  AnimeEmotion _emotion = AnimeEmotion.neutral;
  bool _speechReady = false;
  bool _isListening = false;
  bool _isSpeaking = false;
  bool _wakeMode = false;
  String _liveTranscript = '';
  String _lastVoiceReply = '';

  // Translate & Study controls
  final TextEditingController _toolInputCtrl = TextEditingController();
  String _targetLang = 'English';
  String _toolResult = '';
  bool _toolLoading = false;
  List<AttachmentItem> _toolAttachments = [];

  // Coding Studio controls
  final TextEditingController _codePromptCtrl = TextEditingController();
  String _codeStack = 'Flutter';
  String _codeAction = 'إنشاء مشروع كامل';
  String _codeResult = '';
  bool _codeLoading = false;
  List<GeneratedCodeFile> _extractedFiles = [];

  @override
  void initState() {
    super.initState();
    _activeSession = _newSession();
    _loadData();
    _initTts();
  }

  Future<void> _loadData() async {
    final loaded = await widget.storage.loadSessions();
    if (!mounted) return;
    setState(() {
      _sessions = loaded;
      if (_sessions.isNotEmpty) {
        _activeSession = _sessions.first;
      } else {
        _sessions = [_activeSession];
      }
    });
  }

  Future<void> _initTts() async {
    try {
      await _tts.setLanguage(widget.settings.voiceLocale);
      await _tts.setSpeechRate(widget.settings.ttsRate);
      await _tts.setPitch(widget.settings.ttsPitch);
      _tts.setStartHandler(() {
        if (!mounted) return;
        setState(() {
          _isSpeaking = true;
          _emotion = AnimeEmotion.speaking;
        });
      });
      _tts.setCompletionHandler(() {
        if (!mounted) return;
        setState(() {
          _isSpeaking = false;
          _emotion = _isListening ? AnimeEmotion.listening : AnimeEmotion.neutral;
        });
        if (_wakeMode && _tabIndex == 1 && !_isListening) {
          _startListening(autoSend: true, wakeCheck: true);
        }
      });
      _tts.setErrorHandler((_) {
        if (!mounted) return;
        setState(() {
          _isSpeaking = false;
          _emotion = AnimeEmotion.neutral;
        });
      });
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.voiceLocale != widget.settings.voiceLocale ||
        oldWidget.settings.ttsRate != widget.settings.ttsRate ||
        oldWidget.settings.ttsPitch != widget.settings.ttsPitch) {
      _tts.setLanguage(widget.settings.voiceLocale);
      _tts.setSpeechRate(widget.settings.ttsRate);
      _tts.setPitch(widget.settings.ttsPitch);
    }
  }

  @override
  void dispose() {
    _chatCtrl.dispose();
    _chatScrollCtrl.dispose();
    _toolInputCtrl.dispose();
    _codePromptCtrl.dispose();
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  ChatSession _newSession() => ChatSession(
        id: _uuid.v4(),
        title: 'محادثة جديدة',
        updatedAt: DateTime.now(),
        messages: [],
      );

  Future<void> _persistSessions() async {
    _sessions.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    await widget.storage.saveSessions(_sessions);
  }

  void _startNewChat() {
    setState(() {
      _activeSession = _newSession();
      _sessions.insert(0, _activeSession);
      _pendingAttachments.clear();
      _emotion = AnimeEmotion.happy;
    });
    _persistSessions();
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && _emotion == AnimeEmotion.happy) {
        setState(() => _emotion = AnimeEmotion.neutral);
      }
    });
  }

  Future<void> _deleteSession(ChatSession session) async {
    setState(() {
      _sessions.removeWhere((s) => s.id == session.id);
      if (_activeSession.id == session.id) {
        if (_sessions.isNotEmpty) {
          _activeSession = _sessions.first;
        } else {
          _activeSession = _newSession();
          _sessions.add(_activeSession);
        }
      }
    });
    await _persistSessions();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollCtrl.hasClients) {
        _chatScrollCtrl.animateTo(
          _chatScrollCtrl.position.maxScrollExtent + 120,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _pickImage(ImageSource source, {bool forTool = false}) async {
    try {
      final item = await _files.pickImage(source);
      if (item == null) return;
      setState(() {
        if (forTool) {
          _toolAttachments.add(item);
        } else {
          _pendingAttachments.add(item);
          _mode = AssistantMode.vision;
        }
      });
    } catch (e) {
      _snack('تعذر الوصول للصورة أو الكاميرا: $e');
    }
  }

  Future<void> _pickDoc({bool forTool = false}) async {
    try {
      final item = await _files.pickDocument();
      if (item == null) return;
      setState(() {
        if (forTool) {
          _toolAttachments.add(item);
        } else {
          _pendingAttachments.add(item);
          _mode = AssistantMode.document;
        }
      });
    } catch (e) {
      _snack('تعذر فتح الملف: $e');
    }
  }

  Future<void> _sendChatMessage({
    String? overrideText,
    AssistantMode? overrideMode,
    bool speakReply = false,
  }) async {
    final text = (overrideText ?? _chatCtrl.text).trim();
    final attachments = List<AttachmentItem>.from(_pendingAttachments);
    if (text.isEmpty && attachments.isEmpty) return;
    if (_sending) return;

    final usedMode = overrideMode ?? _mode;
    if (overrideText == null) _chatCtrl.clear();

    final userMsg = ChatMessage(
      id: _uuid.v4(),
      isUser: true,
      text: text.isEmpty ? 'حلل المرفقات المرسلة' : text,
      timestamp: DateTime.now(),
      mode: usedMode,
      attachments: attachments,
    );

    setState(() {
      _sending = true;
      _emotion = AnimeEmotion.thinking;
      _pendingAttachments.clear();
      if (_activeSession.messages.isEmpty) {
        _activeSession.title = text.isNotEmpty
            ? (text.length > 34 ? '${text.substring(0, 34)}...' : text)
            : (attachments.isNotEmpty ? attachments.first.name : 'محادثة');
      }
      _activeSession.messages.add(userMsg);
      _activeSession.updatedAt = DateTime.now();
    });
    _scrollToBottom();
    await _persistSessions();

    try {
      final historyWithoutCurrent = _activeSession.messages
          .sublist(0, _activeSession.messages.length - 1);
      final reply = await _ai.sendMessage(
        settings: widget.settings,
        history: historyWithoutCurrent,
        prompt: text,
        mode: usedMode,
        attachments: attachments,
      );

      final aiMsg = ChatMessage(
        id: _uuid.v4(),
        isUser: false,
        text: reply,
        timestamp: DateTime.now(),
        mode: usedMode,
      );

      setState(() {
        _activeSession.messages.add(aiMsg);
        _activeSession.updatedAt = DateTime.now();
        _lastVoiceReply = reply;
        _emotion = AnimeEmotion.happy;
      });
      await _persistSessions();
      _scrollToBottom();

      if (speakReply) {
        await _speak(reply);
      }
    } catch (e) {
      final errMsg = ChatMessage(
        id: _uuid.v4(),
        isUser: false,
        text: e.toString(),
        timestamp: DateTime.now(),
        mode: usedMode,
        isError: true,
      );
      setState(() {
        _activeSession.messages.add(errMsg);
        _emotion = AnimeEmotion.neutral;
      });
      _scrollToBottom();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _speak(String text) async {
    final clean = text
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' تم إنشاء الكود على الشاشة. ')
        .replaceAll(RegExp(r'[#*_`>]'), '')
        .trim();
    if (clean.isEmpty) return;
    try {
      await _tts.stop();
      await _tts.speak(clean);
    } catch (_) {}
  }

  Future<void> _stopSpeaking() async {
    try {
      await _tts.stop();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _isSpeaking = false;
        _emotion = AnimeEmotion.neutral;
      });
    }
  }

  Future<void> _ensureSpeechReady() async {
    if (_speechReady) return;
    try {
      _speechReady = await _speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() {
              _isListening = false;
              if (!_sending && !_isSpeaking) _emotion = AnimeEmotion.neutral;
            });
          }
        },
        onError: (_) {
          if (!mounted) return;
          setState(() {
            _isListening = false;
            _emotion = AnimeEmotion.neutral;
          });
        },
      );
    } catch (_) {
      _speechReady = false;
    }
  }

  Future<void> _startListening({
    bool autoSend = false,
    bool wakeCheck = false,
    bool writeIntoChat = false,
  }) async {
    await _stopSpeaking();
    await _ensureSpeechReady();
    if (!_speechReady) {
      _snack('التعرف على الصوت غير متاح أو لم تُمنح صلاحية الميكروفون.');
      return;
    }

    setState(() {
      _isListening = true;
      _liveTranscript = '';
      _emotion = AnimeEmotion.listening;
    });

    await _speech.listen(
      localeId: widget.settings.voiceLocale,
      listenMode: ListenMode.confirmation,
      onResult: (res) async {
        final words = res.recognizedWords.trim();
        if (!mounted) return;
        setState(() => _liveTranscript = words);
        if (writeIntoChat) {
          _chatCtrl.text = words;
        }
        if (res.finalResult && words.isNotEmpty) {
          setState(() => _isListening = false);
          await _speech.stop();

          if (autoSend) {
            final wake = widget.settings.character.wakeWord.trim().toLowerCase();
            var finalPrompt = words;
            if (wakeCheck && wake.isNotEmpty) {
              if (!words.toLowerCase().contains(wake)) {
                // Keep listening in wake mode until name is spoken
                if (_wakeMode && _tabIndex == 1) {
                  _startListening(autoSend: true, wakeCheck: true);
                }
                return;
              }
              finalPrompt = words
                  .replaceAll(RegExp(wake, caseSensitive: false), '')
                  .trim();
              if (finalPrompt.isEmpty) {
                await _speak('نعم، أنا معك! كيف أساعدك؟');
                return;
              }
            }
            await _sendChatMessage(
              overrideText: finalPrompt,
              overrideMode: AssistantMode.voice,
              speakReply: widget.settings.autoSpeakInVoiceMode,
            );
          }
        }
      },
    );
  }

  Future<void> _stopListening() async {
    await _speech.stop();
    if (mounted) {
      setState(() {
        _isListening = false;
        _emotion = AnimeEmotion.neutral;
      });
    }
  }

  Future<void> _runTranslateOrStudy(String actionType) async {
    final text = _toolInputCtrl.text.trim();
    if (text.isEmpty && _toolAttachments.isEmpty) {
      _snack('اكتب نصاً أو أرفق صورة/ملف أولاً.');
      return;
    }

    final prompt = switch (actionType) {
      'translate' =>
        'ترجم المحتوى التالي (أو المرفقات) إلى اللغة $_targetLang بدقة ووضوح:\n$text',
      'explain' =>
        'اشرح هذا الدرس أو الموضوع بأسلوب مبسط ومنظم مع أمثلة واضحة:\n$text',
      'solve' =>
        'حل هذه المسألة أو الأسئلة الموجودة في النص أو المرفق خطوة بخطوة مع توضيح القاعدة المستخدمة:\n$text',
      _ =>
        'لخّص هذا المحتوى في نقاط رئيسية منظمة ومرتبة:\n$text',
    };

    setState(() {
      _toolLoading = true;
      _toolResult = '';
    });
    try {
      final res = await _ai.sendMessage(
        settings: widget.settings,
        history: const [],
        prompt: prompt,
        mode: actionType == 'translate'
            ? AssistantMode.translate
            : AssistantMode.study,
        attachments: _toolAttachments,
      );
      setState(() => _toolResult = res);
    } catch (e) {
      setState(() => _toolResult = 'خطأ: $e');
    } finally {
      if (mounted) setState(() => _toolLoading = false);
    }
  }

  Future<void> _runCodingStudio() async {
    final req = _codePromptCtrl.text.trim();
    if (req.isEmpty) {
      _snack('اكتب وصف الكود أو المشروع المطلوب.');
      return;
    }
    final prompt =
        'المطلوب: $_codeAction باستخدام $_codeStack.\n'
        'التفاصيل:\n$req\n\n'
        'التعليمات: اكتب كوداً كاملاً وعملياً دون اختصارات أو TODO. '
        'إذا كان هناك أكثر من ملف، ضع كل ملف في كتلة كود منفصلة واكتب في السطر الأول من الكتلة: `// FILE: path/to/file.ext` (أو `# FILE:` للـ Python).';

    setState(() {
      _codeLoading = true;
      _codeResult = '';
      _extractedFiles = [];
    });
    try {
      final res = await _ai.sendMessage(
        settings: widget.settings,
        history: const [],
        prompt: prompt,
        mode: AssistantMode.coding,
      );
      final files = AiService.extractCodeFiles(res);
      setState(() {
        _codeResult = res;
        _extractedFiles = files;
      });
    } catch (e) {
      setState(() => _codeResult = 'خطأ: $e');
    } finally {
      if (mounted) setState(() => _codeLoading = false);
    }
  }

  void _showHistorySheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        builder: (_, ctrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  const Text(
                    'سجل المحادثات',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _startNewChat();
                    },
                    icon: const Icon(Icons.add),
                    label: const Text('جديدة'),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: _sessions.isEmpty
                  ? const Center(child: Text('لا توجد محادثات محفوظة'))
                  : ListView.builder(
                      controller: ctrl,
                      itemCount: _sessions.length,
                      itemBuilder: (_, i) {
                        final s = _sessions[i];
                        final active = s.id == _activeSession.id;
                        return ListTile(
                          selected: active,
                          leading: Icon(
                            active
                                ? Icons.chat_bubble_rounded
                                : Icons.chat_bubble_outline_rounded,
                          ),
                          title: Text(
                            s.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${s.messages.length} رسالة • ${DateFormat('MM/dd HH:mm').format(s.updatedAt)}',
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                            onPressed: () {
                              _deleteSession(s);
                              Navigator.pop(ctx);
                            },
                          ),
                          onTap: () {
                            setState(() => _activeSession = s);
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildChatTab(),
      _buildVoiceAnimeTab(),
      _buildTranslateStudyTab(),
      _buildCodingTab(),
      _SettingsTab(
        settings: widget.settings,
        onSettingsChanged: widget.onSettingsChanged,
        sessions: _sessions,
        onClearAll: () async {
          await widget.storage.clearAllSessions();
          setState(() {
            _activeSession = _newSession();
            _sessions = [_activeSession];
          });
          _snack('تم مسح جميع المحادثات');
        },
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: widget.settings.character.hairColor.withOpacity(0.22),
              child: Text(
                widget.settings.character.name.isNotEmpty
                    ? widget.settings.character.name.characters.first
                    : 'م',
                style: TextStyle(
                  color: widget.settings.character.hairColor,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              _tabIndex == 0
                  ? widget.settings.character.name
                  : _tabIndex == 1
                      ? 'المحادثة الصوتية'
                      : _tabIndex == 2
                          ? 'الترجمة والتعليم'
                          : _tabIndex == 3
                              ? 'استوديو البرمجة'
                              : 'السجل والإعدادات',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          if (_tabIndex == 0) ...[
            IconButton(
              tooltip: 'سجل المحادثات',
              icon: const Icon(Icons.history_rounded),
              onPressed: _showHistorySheet,
            ),
            IconButton(
              tooltip: 'محادثة جديدة',
              icon: const Icon(Icons.add_comment_rounded),
              onPressed: _startNewChat,
            ),
          ],
          if (widget.settings.apiKey.trim().isEmpty && _tabIndex != 4)
            IconButton(
              tooltip: 'إضافة مفتاح API',
              icon: const Icon(Icons.key_rounded, color: Colors.amber),
              onPressed: () => setState(() => _tabIndex = 4),
            ),
        ],
      ),
      body: IndexedStack(index: _tabIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) {
          if (i != 1 && _isListening) _stopListening();
          setState(() => _tabIndex = i);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_rounded),
            label: 'المحادثة',
          ),
          NavigationDestination(
            icon: Icon(Icons.graphic_eq_rounded),
            label: 'الصوت',
          ),
          NavigationDestination(
            icon: Icon(Icons.school_rounded),
            label: 'تعليم',
          ),
          NavigationDestination(
            icon: Icon(Icons.code_rounded),
            label: 'برمجة',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_rounded),
            label: 'إعدادات',
          ),
        ],
      ),
    );
  }

  // ==================== TAB 1: CHAT ====================
  Widget _buildChatTab() {
    final messages = _activeSession.messages;
    return Column(
      children: [
        if (widget.settings.apiKey.trim().isEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.amber.withOpacity(0.14),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.amber.withOpacity(0.45)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: Colors.amber, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'أضف مفتاح Gemini API من تبويب الإعدادات لتفعيل الذكاء الاصطناعي.',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _tabIndex = 4),
                  child: const Text('فتح'),
                ),
              ],
            ),
          ),

        // Mode chips
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            children: AssistantMode.values.map((m) {
              final selected = _mode == m;
              return Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ChoiceChip(
                  avatar: Icon(m.icon, size: 16),
                  label: Text(m.label),
                  selected: selected,
                  onSelected: (_) => setState(() => _mode = m),
                ),
              );
            }).toList(),
          ),
        ),

        // Messages list
        Expanded(
          child: messages.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AnimeAvatar(
                          config: widget.settings.character,
                          emotion: _emotion,
                          size: 160,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'أهلاً! أنا ${widget.settings.character.name}، مساعدك الذكي الشامل',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.center,
                          children: [
                            _quickChip('اشرح لي مفهوم الذكاء الاصطناعي'),
                            _quickChip('اكتب لي صفحة ويب حديثة بـ HTML و CSS'),
                            _quickChip('ترجم فقرة من العربية للإنجليزية'),
                            _quickChip('نظّم لي خطة مذاكرة أسبوعية'),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  controller: _chatScrollCtrl,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  itemCount: messages.length + (_sending ? 1 : 0),
                  itemBuilder: (_, idx) {
                    if (idx == messages.length) {
                      return const Align(
                        alignment: Alignment.centerRight,
                        child: Padding(
                          padding: EdgeInsets.all(12),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                              SizedBox(width: 10),
                              Text('جاري التفكير...'),
                            ],
                          ),
                        ),
                      );
                    }
                    return _buildMessageBubble(messages[idx]);
                  },
                ),
        ),

        // Pending attachments preview
        if (_pendingAttachments.isNotEmpty)
          SizedBox(
            height: 62,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              itemCount: _pendingAttachments.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final att = _pendingAttachments[i];
                return Chip(
                  avatar: att.isImage && File(att.path).existsSync()
                      ? ClipOval(
                          child: Image.file(
                            File(att.path),
                            width: 22,
                            height: 22,
                            fit: BoxFit.cover,
                          ),
                        )
                      : const Icon(Icons.insert_drive_file_rounded, size: 18),
                  label: Text(
                    att.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onDeleted: () => setState(() => _pendingAttachments.removeAt(i)),
                );
              },
            ),
          ),

        // Input bar
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color,
              border: Border(
                top: BorderSide(
                  color: Theme.of(context).dividerColor.withOpacity(0.2),
                ),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'إرفاق صورة أو ملف',
                  icon: const Icon(Icons.attach_file_rounded),
                  onPressed: () => _showAttachmentSheet(forTool: false),
                ),
                Expanded(
                  child: TextField(
                    controller: _chatCtrl,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendChatMessage(),
                    decoration: InputDecoration(
                      hintText: 'اكتب طلبك أو سؤالك...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'إملاء صوتي',
                  icon: Icon(
                    _isListening ? Icons.stop_circle : Icons.mic_rounded,
                    color: _isListening ? Colors.redAccent : null,
                  ),
                  onPressed: () {
                    if (_isListening) {
                      _stopListening();
                    } else {
                      _startListening(writeIntoChat: true);
                    }
                  },
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    shape: const CircleBorder(),
                    padding: const EdgeInsets.all(12),
                  ),
                  onPressed: _sending ? null : () => _sendChatMessage(),
                  child: const Icon(Icons.send_rounded, size: 20),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _quickChip(String label) {
    return ActionChip(
      label: Text(label, style: const TextStyle(fontSize: 12.5)),
      onPressed: () {
        _chatCtrl.text = label;
        _sendChatMessage();
      },
    );
  }

  void _showAttachmentSheet({required bool forTool}) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_rounded),
              title: const Text('التقاط صورة بالكاميرا'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera, forTool: forTool);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('اختيار صورة من المعرض'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery, forTool: forTool);
              },
            ),
            ListTile(
              leading: const Icon(Icons.description_rounded),
              title: const Text('رفع ملف (PDF, Word, Excel, كود...)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickDoc(forTool: forTool);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessage msg) {
    final isUser = msg.isUser;
    final cs = Theme.of(context).colorScheme;
    final bg = msg.isError
        ? Colors.red.withOpacity(0.16)
        : isUser
            ? cs.primaryContainer
            : Theme.of(context).cardTheme.color;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.88,
        ),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: msg.isError
              ? Border.all(color: Colors.redAccent.withOpacity(0.5))
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (msg.attachments.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: msg.attachments.map((att) {
                  if (att.isImage && File(att.path).existsSync()) {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(
                        File(att.path),
                        width: 140,
                        height: 110,
                        fit: BoxFit.cover,
                      ),
                    );
                  }
                  return Chip(
                    avatar: const Icon(Icons.attach_file, size: 16),
                    label: Text(att.name, style: const TextStyle(fontSize: 11)),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
            ],
            if (isUser)
              SelectableText(msg.text, style: const TextStyle(fontSize: 15))
            else
              MarkdownBody(
                data: msg.text,
                selectable: true,
                styleSheet: MarkdownStyleSheet(
                  p: const TextStyle(fontSize: 14.5, height: 1.55),
                  code: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                    backgroundColor: Colors.black.withOpacity(0.2),
                  ),
                ),
              ),
            if (!isUser && !msg.isError) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                children: [
                  IconButton(
                    iconSize: 18,
                    tooltip: 'نسخ',
                    icon: const Icon(Icons.copy_rounded),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: msg.text));
                      _snack('تم النسخ');
                    },
                  ),
                  IconButton(
                    iconSize: 18,
                    tooltip: 'قراءة صوتية',
                    icon: const Icon(Icons.volume_up_rounded),
                    onPressed: () => _speak(msg.text),
                  ),
                  IconButton(
                    iconSize: 18,
                    tooltip: 'تصدير HTML/طباعة PDF',
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    onPressed: () => _files.exportAndShareHtmlReport(
                      title: 'تقرير المساعد الذكي',
                      markdownContent: msg.text,
                    ),
                  ),
                  IconButton(
                    iconSize: 18,
                    tooltip: 'تصدير Markdown',
                    icon: const Icon(Icons.download_rounded),
                    onPressed: () {
                      final codeFiles = AiService.extractCodeFiles(msg.text);
                      if (codeFiles.length > 1) {
                        _files.exportCodeProjectZip(codeFiles);
                      } else {
                        _files.exportAndShareText(
                          content: msg.text,
                          filename: 'reply_${DateTime.now().millisecondsSinceEpoch}.md',
                        );
                      }
                    },
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ==================== TAB 2: VOICE & ANIME ====================
  Widget _buildVoiceAnimeTab() {
    final wakeWord = widget.settings.character.wakeWord;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          AnimeAvatar(
            config: widget.settings.character,
            emotion: _emotion,
            size: 250,
          ),
          const SizedBox(height: 18),
          Card(
            child: SwitchListTile(
              title: Text('تفعيل الاستدعاء بالاسم ("$wakeWord")'),
              subtitle: const Text(
                'يعمل داخل هذه الشاشة فقط بالاستماع المستمر عند نطق اسم المساعد',
              ),
              value: _wakeMode,
              onChanged: (v) async {
                setState(() => _wakeMode = v);
                if (v) {
                  await _startListening(autoSend: true, wakeCheck: true);
                } else {
                  await _stopListening();
                }
              },
            ),
          ),
          const SizedBox(height: 14),
          if (_liveTranscript.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'كلامك:',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    const SizedBox(height: 4),
                    Text(_liveTranscript, style: const TextStyle(fontSize: 15)),
                  ],
                ),
              ),
            ),
          if (_lastVoiceReply.isNotEmpty) ...[
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'رد ${widget.settings.character.name}:',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                    const SizedBox(height: 6),
                    Text(_lastVoiceReply, style: const TextStyle(fontSize: 14.5)),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_isSpeaking)
                FilledButton.tonalIcon(
                  onPressed: _stopSpeaking,
                  icon: const Icon(Icons.volume_off_rounded),
                  label: const Text('إيقاف الصوت'),
                ),
              if (_isSpeaking) const SizedBox(width: 12),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
                  backgroundColor: _isListening
                      ? Colors.redAccent
                      : widget.settings.character.hairColor,
                ),
                onPressed: _sending
                    ? null
                    : () {
                        if (_isListening) {
                          _stopListening();
                        } else {
                          _startListening(autoSend: true, wakeCheck: false);
                        }
                      },
                icon: Icon(_isListening ? Icons.stop_rounded : Icons.mic_rounded),
                label: Text(
                  _sending
                      ? 'جاري الرد...'
                      : _isListening
                          ? 'إيقاف الاستماع'
                          : 'تحدّث الآن',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==================== TAB 3: TRANSLATE & STUDY ====================
  Widget _buildTranslateStudyTab() {
    const langs = [
      'English',
      'العربية',
      'Français',
      'Español',
      'Deutsch',
      'Türkçe',
      '日本語',
      '한국어',
      '中文',
      'Русский',
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'اللغة المستهدفة للترجمة:',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      DropdownButton<String>(
                        value: _targetLang,
                        items: langs
                            .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _targetLang = v);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _toolInputCtrl,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      hintText: 'الصق النص أو السؤال أو الدرس هنا، أو أرفق صورة/ملف...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_toolAttachments.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      children: _toolAttachments
                          .asMap()
                          .entries
                          .map((e) => Chip(
                                label: Text(e.value.name),
                                onDeleted: () => setState(
                                    () => _toolAttachments.removeAt(e.key)),
                              ))
                          .toList(),
                    ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _showAttachmentSheet(forTool: true),
                        icon: const Icon(Icons.attach_file_rounded),
                        label: const Text('إرفاق صورة/ملف'),
                      ),
                      FilledButton.icon(
                        onPressed: _toolLoading
                            ? null
                            : () => _runTranslateOrStudy('translate'),
                        icon: const Icon(Icons.translate_rounded),
                        label: const Text('ترجمة'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _toolLoading
                            ? null
                            : () => _runTranslateOrStudy('explain'),
                        icon: const Icon(Icons.menu_book_rounded),
                        label: const Text('شرح درس'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _toolLoading
                            ? null
                            : () => _runTranslateOrStudy('solve'),
                        icon: const Icon(Icons.calculate_rounded),
                        label: const Text('حل مسألة'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _toolLoading
                            ? null
                            : () => _runTranslateOrStudy('summarize'),
                        icon: const Icon(Icons.summarize_rounded),
                        label: const Text('تلخيص'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (_toolLoading) const Center(child: CircularProgressIndicator()),
          if (_toolResult.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'النتيجة',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.volume_up_rounded),
                          onPressed: () => _speak(_toolResult),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _toolResult));
                            _snack('تم النسخ');
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.share_rounded),
                          onPressed: () => _files.exportAndShareHtmlReport(
                            title: 'ملخص / ترجمة المساعد الذكي',
                            markdownContent: _toolResult,
                          ),
                        ),
                      ],
                    ),
                    const Divider(),
                    MarkdownBody(data: _toolResult, selectable: true),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ==================== TAB 4: CODING STUDIO ====================
  Widget _buildCodingTab() {
    const stacks = [
      'Flutter',
      'Android (Kotlin)',
      'iOS (Swift)',
      'Web (HTML/CSS/JS)',
      'Python',
      'Node.js / API',
      'React / Next.js',
    ];
    const actions = [
      'إنشاء مشروع كامل',
      'كتابة كود',
      'شرح كود',
      'تصحيح أخطاء',
      'تصميم واجهة UI',
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _codeStack,
                          decoration: const InputDecoration(
                            labelText: 'المنصة / اللغة',
                            border: OutlineInputBorder(),
                          ),
                          items: stacks
                              .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _codeStack = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          value: _codeAction,
                          decoration: const InputDecoration(
                            labelText: 'المهمة',
                            border: OutlineInputBorder(),
                          ),
                          items: actions
                              .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _codeAction = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _codePromptCtrl,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      hintText: 'صف المشروع أو الصق الكود المطلوب شرحه أو إصلاحه...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _codeLoading ? null : _runCodingStudio,
                    icon: const Icon(Icons.rocket_launch_rounded),
                    label: Text(_codeLoading ? 'جاري التوليد...' : 'تنفيذ'),
                  ),
                ],
              ),
            ),
          ),
          if (_extractedFiles.isNotEmpty) ...[
            const SizedBox(height: 12),
            Card(
              color: Colors.indigo.withOpacity(0.14),
              child: ListTile(
                leading: const Icon(Icons.folder_zip_rounded),
                title: Text('تم استخراج ${_extractedFiles.length} ملفات برمجية'),
                subtitle: Text(
                  _extractedFiles.map((f) => f.filename).join(' • '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: FilledButton(
                  onPressed: () => _files.exportCodeProjectZip(_extractedFiles),
                  child: const Text('تصدير ZIP'),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_codeLoading) const Center(child: CircularProgressIndicator()),
          if (_codeResult.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'المخرجات البرمجية',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _codeResult));
                            _snack('تم النسخ');
                          },
                        ),
                      ],
                    ),
                    const Divider(),
                    MarkdownBody(data: _codeResult, selectable: true),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ==================== TAB 5: SETTINGS & ANIME CUSTOMIZER ====================
class _SettingsTab extends StatefulWidget {
  final AppSettings settings;
  final Future<void> Function(AppSettings) onSettingsChanged;
  final List<ChatSession> sessions;
  final Future<void> Function() onClearAll;

  const _SettingsTab({
    required this.settings,
    required this.onSettingsChanged,
    required this.sessions,
    required this.onClearAll,
  });

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  late TextEditingController _apiKeyCtrl;
  late TextEditingController _nameCtrl;
  late TextEditingController _wakeCtrl;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    _apiKeyCtrl = TextEditingController(text: widget.settings.apiKey);
    _nameCtrl = TextEditingController(text: widget.settings.character.name);
    _wakeCtrl = TextEditingController(text: widget.settings.character.wakeWord);
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    _nameCtrl.dispose();
    _wakeCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final c = s.character;
    const hairPalette = [
      0xFF6C63FF,
      0xFFFF7AA2,
      0xFF1E293B,
      0xFFC084FC,
      0xFF0EA5E9,
      0xFF10B981,
      0xFFF59E0B,
    ];
    const eyePalette = [
      0xFF00D4FF,
      0xFF7C4DFF,
      0xFF34D399,
      0xFFF472B6,
      0xFFFBBF24,
      0xFFEF4444,
    ];

    final allAttachments = widget.sessions
        .expand((sess) => sess.messages)
        .expand((m) => m.attachments)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // API Config
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'إعداد الذكاء الاصطناعي (Gemini API)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'يُحفظ المفتاح محلياً على جهازك فقط. احصل على مفتاحك من Google AI Studio.',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _apiKeyCtrl,
                    obscureText: _obscure,
                    decoration: InputDecoration(
                      labelText: 'Gemini API Key',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure ? Icons.visibility : Icons.visibility_off,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: s.model,
                    decoration: const InputDecoration(
                      labelText: 'النموذج',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'gemini-2.0-flash',
                        child: Text('Gemini 2.0 Flash (سريع وشامل)'),
                      ),
                      DropdownMenuItem(
                        value: 'gemini-1.5-flash',
                        child: Text('Gemini 1.5 Flash'),
                      ),
                      DropdownMenuItem(
                        value: 'gemini-1.5-pro',
                        child: Text('Gemini 1.5 Pro (تحليل وبرمجة متقدمة)'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        widget.onSettingsChanged(s.copyWith(model: v));
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () {
                      widget.onSettingsChanged(
                        s.copyWith(apiKey: _apiKeyCtrl.text.trim()),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم حفظ مفتاح API')),
                      );
                    },
                    icon: const Icon(Icons.save_rounded),
                    label: const Text('حفظ المفتاح'),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Anime Character Customizer
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'تخصيص شخصية الأنمي',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: AnimeAvatar(
                      config: c,
                      emotion: AnimeEmotion.happy,
                      size: 160,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: AnimeCharacterConfig.presets.map((preset) {
                      final selected = c.presetId == preset.presetId;
                      return ChoiceChip(
                        label: Text(preset.name),
                        selected: selected,
                        onSelected: (_) {
                          _nameCtrl.text = preset.name;
                          _wakeCtrl.text = preset.wakeWord;
                          widget.onSettingsChanged(s.copyWith(character: preset));
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'اسم الشخصية',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) => widget.onSettingsChanged(
                            s.copyWith(character: c.copyWith(name: v)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _wakeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'كلمة الاستدعاء',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) => widget.onSettingsChanged(
                            s.copyWith(character: c.copyWith(wakeWord: v)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('شعر طويل'),
                    value: c.isLongHair,
                    onChanged: (v) => widget.onSettingsChanged(
                      s.copyWith(character: c.copyWith(isLongHair: v)),
                    ),
                  ),
                  const Text('لون الشعر:', style: TextStyle(fontSize: 13)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: hairPalette
                        .map((col) => GestureDetector(
                              onTap: () => widget.onSettingsChanged(
                                s.copyWith(
                                  character: c.copyWith(hairColorValue: col),
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 15,
                                backgroundColor: Color(col),
                                child: c.hairColorValue == col
                                    ? const Icon(Icons.check,
                                        color: Colors.white, size: 16)
                                    : null,
                              ),
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 10),
                  const Text('لون العين:', style: TextStyle(fontSize: 13)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: eyePalette
                        .map((col) => GestureDetector(
                              onTap: () => widget.onSettingsChanged(
                                s.copyWith(
                                  character: c.copyWith(eyeColorValue: col),
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 15,
                                backgroundColor: Color(col),
                                child: c.eyeColorValue == col
                                    ? const Icon(Icons.check,
                                        color: Colors.white, size: 16)
                                    : null,
                              ),
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Voice & Theme
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'الصوت والمظهر',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('الوضع الداكن'),
                    value: s.isDarkMode,
                    onChanged: (v) =>
                        widget.onSettingsChanged(s.copyWith(isDarkMode: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('نطق الردود تلقائياً في وضع الصوت'),
                    value: s.autoSpeakInVoiceMode,
                    onChanged: (v) => widget.onSettingsChanged(
                      s.copyWith(autoSpeakInVoiceMode: v),
                    ),
                  ),
                  DropdownButtonFormField<String>(
                    value: s.voiceLocale,
                    decoration: const InputDecoration(
                      labelText: 'لغة الصوت',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'ar-EG', child: Text('العربية (مصر)')),
                      DropdownMenuItem(value: 'ar-SA', child: Text('العربية (السعودية)')),
                      DropdownMenuItem(value: 'en-US', child: Text('English (US)')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        widget.onSettingsChanged(s.copyWith(voiceLocale: v));
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  Text('سرعة النطق: ${s.ttsRate.toStringAsFixed(2)}'),
                  Slider(
                    value: s.ttsRate,
                    min: 0.25,
                    max: 0.9,
                    onChanged: (v) =>
                        widget.onSettingsChanged(s.copyWith(ttsRate: v)),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Library summary & clear
          Card(
            child: ListTile(
              leading: const Icon(Icons.folder_copy_rounded),
              title: const Text('سجل المحادثات والملفات'),
              subtitle: Text(
                '${widget.sessions.length} محادثة • ${allAttachments.length} مرفق',
              ),
              trailing: TextButton.icon(
                onPressed: widget.onClearAll,
                icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
                label: const Text('مسح الكل',
                    style: TextStyle(color: Colors.redAccent)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
