import 'dart:convert';

enum AiProvider { gemini, openaiCompatible }

enum AppThemeChoice { system, light, dark }

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.timestamp,
    this.isError = false,
  });

  final String id;
  final String role; // 'user' or 'assistant'
  final String content;
  final DateTime timestamp;
  final bool isError;

  bool get isUser => role == 'user';

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'content': content,
        'timestamp': timestamp.toIso8601String(),
        'isError': isError,
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
        role: json['role'] as String? ?? 'assistant',
        content: json['content'] as String? ?? '',
        timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
        isError: json['isError'] as bool? ?? false,
      );
}

class Conversation {
  Conversation({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
  });

  final String id;
  String title;
  DateTime updatedAt;
  final List<ChatMessage> messages;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'updatedAt': updatedAt.toIso8601String(),
        'messages': messages.map((m) => m.toJson()).toList(),
      };

  factory Conversation.fromJson(Map<String, dynamic> json) => Conversation(
        id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
        title: json['title'] as String? ?? 'محادثة جديدة',
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
        messages: (json['messages'] as List<dynamic>? ?? [])
            .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );

  static String encodeList(List<Conversation> items) =>
      jsonEncode(items.map((c) => c.toJson()).toList());

  static List<Conversation> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => Conversation.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }
}

class BotSettings {
  const BotSettings({
    this.provider = AiProvider.gemini,
    this.apiKey = '',
    this.model = 'gemini-2.0-flash',
    this.baseUrl = 'https://api.openai.com/v1',
    this.systemPrompt =
        'أنت مساعد ذكاء اصطناعي ودود ودقيق. أجب باللغة العربية بأسلوب واضح ومنظم ومختصر.',
    this.themeChoice = AppThemeChoice.system,
  });

  final AiProvider provider;
  final String apiKey;
  final String model;
  final String baseUrl;
  final String systemPrompt;
  final AppThemeChoice themeChoice;

  bool get hasApiKey => apiKey.trim().isNotEmpty;

  BotSettings copyWith({
    AiProvider? provider,
    String? apiKey,
    String? model,
    String? baseUrl,
    String? systemPrompt,
    AppThemeChoice? themeChoice,
  }) =>
      BotSettings(
        provider: provider ?? this.provider,
        apiKey: apiKey ?? this.apiKey,
        model: model ?? this.model,
        baseUrl: baseUrl ?? this.baseUrl,
        systemPrompt: systemPrompt ?? this.systemPrompt,
        themeChoice: themeChoice ?? this.themeChoice,
      );

  Map<String, dynamic> toJson() => {
        'provider': provider.name,
        'apiKey': apiKey,
        'model': model,
        'baseUrl': baseUrl,
        'systemPrompt': systemPrompt,
        'themeChoice': themeChoice.name,
      };

  factory BotSettings.fromJson(Map<String, dynamic> json) {
    final providerName = json['provider'] as String? ?? AiProvider.gemini.name;
    final themeName = json['themeChoice'] as String? ?? AppThemeChoice.system.name;
    return BotSettings(
      provider: AiProvider.values.firstWhere(
        (p) => p.name == providerName,
        orElse: () => AiProvider.gemini,
      ),
      apiKey: json['apiKey'] as String? ?? '',
      model: (json['model'] as String? ?? '').trim().isEmpty
          ? 'gemini-2.0-flash'
          : (json['model'] as String).trim(),
      baseUrl: (json['baseUrl'] as String? ?? '').trim().isEmpty
          ? 'https://api.openai.com/v1'
          : (json['baseUrl'] as String).trim(),
      systemPrompt: json['systemPrompt'] as String? ??
          'أنت مساعد ذكاء اصطناعي ودود ودقيق. أجب باللغة العربية بأسلوب واضح ومنظم ومختصر.',
      themeChoice: AppThemeChoice.values.firstWhere(
        (t) => t.name == themeName,
        orElse: () => AppThemeChoice.system,
      ),
    );
  }
}
