import 'package:flutter/material.dart';

enum AssistantMode {
  general,
  voice,
  vision,
  document,
  translate,
  study,
  coding,
}

extension AssistantModeX on AssistantMode {
  String get label {
    switch (this) {
      case AssistantMode.general:
        return 'عام';
      case AssistantMode.voice:
        return 'صوتي';
      case AssistantMode.vision:
        return 'صور';
      case AssistantMode.document:
        return 'ملفات';
      case AssistantMode.translate:
        return 'ترجمة';
      case AssistantMode.study:
        return 'تعليم';
      case AssistantMode.coding:
        return 'برمجة';
    }
  }

  IconData get icon {
    switch (this) {
      case AssistantMode.general:
        return Icons.auto_awesome;
      case AssistantMode.voice:
        return Icons.mic_rounded;
      case AssistantMode.vision:
        return Icons.image_search_rounded;
      case AssistantMode.document:
        return Icons.description_rounded;
      case AssistantMode.translate:
        return Icons.translate_rounded;
      case AssistantMode.study:
        return Icons.school_rounded;
      case AssistantMode.coding:
        return Icons.code_rounded;
    }
  }

  String get systemHint {
    switch (this) {
      case AssistantMode.general:
        return 'أنت مساعد ذكاء اصطناعي شخصي شامل وذكي ومتعاون. أجب بدقة ووضوح وبأسلوب طبيعي ومنظم باللغة التي يكتب بها المستخدم (العربية افتراضياً). نفّذ الأوامر وقدم خطوات عملية مباشرة.';
      case AssistantMode.voice:
        return 'أنت تتحدث الآن مباشرة مع المستخدم في محادثة صوتية حية. اجعل إجاباتك مختصرة وطبيعية وسلسة للنطق الصوتي، وتجنب الجداول الطويلة والرموز غير الضرورية.';
      case AssistantMode.vision:
        return 'أنت خبير في تحليل الصور والمستندات والرسومات وحل المسائل الموجودة في الصور. صف المحتوى بدقة، اقرأ النصوص إن وجدت، وحل أي مسألة أو سؤال خطوة بخطوة.';
      case AssistantMode.document:
        return 'أنت خبير في تحليل المستندات والملفات (PDF, Word, Excel, نصوص). لخّص المحتوى، استخرج النقاط الأساسية، وحل الأسئلة والتمارين الموجودة بإجابات نموذجية منظمة.';
      case AssistantMode.translate:
        return 'أنت مترجم احترافي متعدد اللغات. ترجم بدقة مع الحفاظ على المعنى والسياق والنبرة. عند الحاجة، أضف ملاحظة سريعة حول المصطلحات المهمة.';
      case AssistantMode.study:
        return 'أنت معلم وخبير أكاديمي بارع. اشرح الدروس والمحاضرات بأسلوب مبسط ومنظم، وحل المسائل والأسئلة التعليمية مع توضيح خطوات الحل بالتفصيل.';
      case AssistantMode.coding:
        return 'أنت مهندس برمجيات خبير في Flutter وAndroid (Kotlin) وiOS (Swift) والويب (HTML/CSS/JS) وPython وتصميم الأنظمة. اكتب أكواداً كاملة ونظيفة وجاهزة للتشغيل دون اختصارات أو TODO. عند إنشاء مشروع متعدد الملفات، ضع كل ملف في كتلة كود مع مساره هكذا: `// FILE: path/to/file.ext` في أول سطر داخل الكتلة أو قبله بعنوان واضح.';
    }
  }
}

enum AnimeEmotion {
  neutral,
  listening,
  thinking,
  speaking,
  happy,
}

class AnimeCharacterConfig {
  final String presetId;
  final String name;
  final String wakeWord;
  final int hairColorValue;
  final int eyeColorValue;
  final int accentColorValue;
  final int skinColorValue;
  final bool isLongHair;

  const AnimeCharacterConfig({
    this.presetId = 'sora',
    this.name = 'سورا',
    this.wakeWord = 'سورا',
    this.hairColorValue = 0xFF6C63FF,
    this.eyeColorValue = 0xFF00D4FF,
    this.accentColorValue = 0xFFFF6B9D,
    this.skinColorValue = 0xFFFFE4D6,
    this.isLongHair = true,
  });

  Color get hairColor => Color(hairColorValue);
  Color get eyeColor => Color(eyeColorValue);
  Color get accentColor => Color(accentColorValue);
  Color get skinColor => Color(skinColorValue);

  AnimeCharacterConfig copyWith({
    String? presetId,
    String? name,
    String? wakeWord,
    int? hairColorValue,
    int? eyeColorValue,
    int? accentColorValue,
    int? skinColorValue,
    bool? isLongHair,
  }) {
    return AnimeCharacterConfig(
      presetId: presetId ?? this.presetId,
      name: name ?? this.name,
      wakeWord: wakeWord ?? this.wakeWord,
      hairColorValue: hairColorValue ?? this.hairColorValue,
      eyeColorValue: eyeColorValue ?? this.eyeColorValue,
      accentColorValue: accentColorValue ?? this.accentColorValue,
      skinColorValue: skinColorValue ?? this.skinColorValue,
      isLongHair: isLongHair ?? this.isLongHair,
    );
  }

  Map<String, dynamic> toJson() => {
        'presetId': presetId,
        'name': name,
        'wakeWord': wakeWord,
        'hairColorValue': hairColorValue,
        'eyeColorValue': eyeColorValue,
        'accentColorValue': accentColorValue,
        'skinColorValue': skinColorValue,
        'isLongHair': isLongHair,
      };

  factory AnimeCharacterConfig.fromJson(Map<String, dynamic> json) {
    return AnimeCharacterConfig(
      presetId: json['presetId'] as String? ?? 'sora',
      name: json['name'] as String? ?? 'سورا',
      wakeWord: json['wakeWord'] as String? ?? 'سورا',
      hairColorValue: json['hairColorValue'] as int? ?? 0xFF6C63FF,
      eyeColorValue: json['eyeColorValue'] as int? ?? 0xFF00D4FF,
      accentColorValue: json['accentColorValue'] as int? ?? 0xFFFF6B9D,
      skinColorValue: json['skinColorValue'] as int? ?? 0xFFFFE4D6,
      isLongHair: json['isLongHair'] as bool? ?? true,
    );
  }

  static const List<AnimeCharacterConfig> presets = [
    AnimeCharacterConfig(
      presetId: 'sora',
      name: 'سورا',
      wakeWord: 'سورا',
      hairColorValue: 0xFF6C63FF,
      eyeColorValue: 0xFF00D4FF,
      accentColorValue: 0xFFFF6B9D,
      skinColorValue: 0xFFFFE4D6,
      isLongHair: true,
    ),
    AnimeCharacterConfig(
      presetId: 'noor',
      name: 'نور',
      wakeWord: 'نور',
      hairColorValue: 0xFFFF7AA2,
      eyeColorValue: 0xFF7C4DFF,
      accentColorValue: 0xFFFFD166,
      skinColorValue: 0xFFFFEAD9,
      isLongHair: true,
    ),
    AnimeCharacterConfig(
      presetId: 'kairo',
      name: 'كايرو',
      wakeWord: 'كايرو',
      hairColorValue: 0xFF1E293B,
      eyeColorValue: 0xFF38BDF8,
      accentColorValue: 0xFF22D3EE,
      skinColorValue: 0xFFF7D5C4,
      isLongHair: false,
    ),
    AnimeCharacterConfig(
      presetId: 'luna',
      name: 'لونا',
      wakeWord: 'لونا',
      hairColorValue: 0xFFC084FC,
      eyeColorValue: 0xFFF472B6,
      accentColorValue: 0xFF34D399,
      skinColorValue: 0xFFFFE9DE,
      isLongHair: false,
    ),
  ];
}

class AttachmentItem {
  final String id;
  final String name;
  final String mimeType;
  final String path;
  final bool isImage;
  final int sizeBytes;
  final DateTime createdAt;

  /// Extracted text for txt/docx/xlsx/code files
  final String? extractedText;

  /// Transient base64 payload (not persisted in SharedPreferences for size reasons)
  final String? base64Data;

  const AttachmentItem({
    required this.id,
    required this.name,
    required this.mimeType,
    required this.path,
    required this.isImage,
    required this.sizeBytes,
    required this.createdAt,
    this.extractedText,
    this.base64Data,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'mimeType': mimeType,
        'path': path,
        'isImage': isImage,
        'sizeBytes': sizeBytes,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AttachmentItem.fromJson(Map<String, dynamic> json) {
    return AttachmentItem(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? 'file',
      mimeType: json['mimeType'] as String? ?? 'application/octet-stream',
      path: json['path'] as String? ?? '',
      isImage: json['isImage'] as bool? ?? false,
      sizeBytes: json['sizeBytes'] as int? ?? 0,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class ChatMessage {
  final String id;
  final bool isUser;
  final String text;
  final DateTime timestamp;
  final AssistantMode mode;
  final List<AttachmentItem> attachments;
  final bool isError;

  const ChatMessage({
    required this.id,
    required this.isUser,
    required this.text,
    required this.timestamp,
    this.mode = AssistantMode.general,
    this.attachments = const [],
    this.isError = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'isUser': isUser,
        'text': text,
        'timestamp': timestamp.toIso8601String(),
        'mode': mode.name,
        'attachments': attachments.map((e) => e.toJson()).toList(),
        'isError': isError,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    final modeName = json['mode'] as String? ?? AssistantMode.general.name;
    final mode = AssistantMode.values.firstWhere(
      (m) => m.name == modeName,
      orElse: () => AssistantMode.general,
    );
    return ChatMessage(
      id: json['id'] as String? ?? '',
      isUser: json['isUser'] as bool? ?? false,
      text: json['text'] as String? ?? '',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
          DateTime.now(),
      mode: mode,
      attachments: (json['attachments'] as List<dynamic>? ?? [])
          .map((e) => AttachmentItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      isError: json['isError'] as bool? ?? false,
    );
  }
}

class ChatSession {
  final String id;
  String title;
  DateTime updatedAt;
  final List<ChatMessage> messages;

  ChatSession({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'updatedAt': updatedAt.toIso8601String(),
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory ChatSession.fromJson(Map<String, dynamic> json) {
    return ChatSession(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? 'محادثة جديدة',
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
      messages: (json['messages'] as List<dynamic>? ?? [])
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class AppSettings {
  final String apiKey;
  final String model;
  final String voiceLocale;
  final double ttsRate;
  final double ttsPitch;
  final bool autoSpeakInVoiceMode;
  final bool isDarkMode;
  final AnimeCharacterConfig character;

  const AppSettings({
    this.apiKey = '',
    this.model = 'gemini-2.0-flash',
    this.voiceLocale = 'ar-EG',
    this.ttsRate = 0.5,
    this.ttsPitch = 1.05,
    this.autoSpeakInVoiceMode = true,
    this.isDarkMode = true,
    this.character = const AnimeCharacterConfig(),
  });

  AppSettings copyWith({
    String? apiKey,
    String? model,
    String? voiceLocale,
    double? ttsRate,
    double? ttsPitch,
    bool? autoSpeakInVoiceMode,
    bool? isDarkMode,
    AnimeCharacterConfig? character,
  }) {
    return AppSettings(
      apiKey: apiKey ?? this.apiKey,
      model: model ?? this.model,
      voiceLocale: voiceLocale ?? this.voiceLocale,
      ttsRate: ttsRate ?? this.ttsRate,
      ttsPitch: ttsPitch ?? this.ttsPitch,
      autoSpeakInVoiceMode: autoSpeakInVoiceMode ?? this.autoSpeakInVoiceMode,
      isDarkMode: isDarkMode ?? this.isDarkMode,
      character: character ?? this.character,
    );
  }

  Map<String, dynamic> toJson() => {
        'apiKey': apiKey,
        'model': model,
        'voiceLocale': voiceLocale,
        'ttsRate': ttsRate,
        'ttsPitch': ttsPitch,
        'autoSpeakInVoiceMode': autoSpeakInVoiceMode,
        'isDarkMode': isDarkMode,
        'character': character.toJson(),
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      apiKey: json['apiKey'] as String? ?? '',
      model: json['model'] as String? ?? 'gemini-2.0-flash',
      voiceLocale: json['voiceLocale'] as String? ?? 'ar-EG',
      ttsRate: (json['ttsRate'] as num?)?.toDouble() ?? 0.5,
      ttsPitch: (json['ttsPitch'] as num?)?.toDouble() ?? 1.05,
      autoSpeakInVoiceMode: json['autoSpeakInVoiceMode'] as bool? ?? true,
      isDarkMode: json['isDarkMode'] as bool? ?? true,
      character: json['character'] is Map<String, dynamic>
          ? AnimeCharacterConfig.fromJson(
              json['character'] as Map<String, dynamic>)
          : const AnimeCharacterConfig(),
    );
  }
}

class GeneratedCodeFile {
  final String filename;
  final String language;
  final String content;

  const GeneratedCodeFile({
    required this.filename,
    required this.language,
    required this.content,
  });
}
