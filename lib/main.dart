import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_screen.dart';
import 'models.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AiBotApp());
}

class AiBotApp extends StatefulWidget {
  const AiBotApp({super.key});

  @override
  State<AiBotApp> createState() => _AiBotAppState();
}

class _AiBotAppState extends State<AiBotApp> {
  static const String _settingsKey = 'bot_settings_v1';
  static const String _conversationsKey = 'bot_conversations_v1';

  BotSettings _settings = const BotSettings();
  List<Conversation> _conversations = [];
  String _activeConversationId = '';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  Conversation _createEmptyConversation() => Conversation(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        title: 'محادثة جديدة',
        updatedAt: DateTime.now(),
        messages: [],
      );

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();

    final rawSettings = prefs.getString(_settingsKey);
    if (rawSettings != null && rawSettings.isNotEmpty) {
      try {
        _settings = BotSettings.fromJson(
          Map<String, dynamic>.from(jsonDecode(rawSettings) as Map),
        );
      } catch (_) {
        _settings = const BotSettings();
      }
    }

    final rawConversations = prefs.getString(_conversationsKey);
    if (rawConversations != null && rawConversations.isNotEmpty) {
      try {
        _conversations = Conversation.decodeList(rawConversations);
      } catch (_) {
        _conversations = [];
      }
    }

    if (_conversations.isEmpty) {
      final first = _createEmptyConversation();
      _conversations = [first];
    }
    _activeConversationId = _conversations.first.id;

    if (!mounted) return;
    setState(() => _loaded = true);
  }

  Future<void> _saveSettings(BotSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
    if (!mounted) return;
    setState(() => _settings = settings);
  }

  Future<void> _saveConversations() async {
    _conversations.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_conversationsKey, Conversation.encodeList(_conversations));
  }

  void _newConversation() {
    final created = _createEmptyConversation();
    setState(() {
      _conversations.insert(0, created);
      _activeConversationId = created.id;
    });
    _saveConversations();
  }

  void _selectConversation(String id) {
    setState(() => _activeConversationId = id);
  }

  void _deleteConversation(String id) {
    setState(() {
      _conversations.removeWhere((c) => c.id == id);
      if (_conversations.isEmpty) {
        _conversations.add(_createEmptyConversation());
      }
      if (!_conversations.any((c) => c.id == _activeConversationId)) {
        _activeConversationId = _conversations.first.id;
      }
    });
    _saveConversations();
  }

  void _clearAllConversations() {
    final fresh = _createEmptyConversation();
    setState(() {
      _conversations = [fresh];
      _activeConversationId = fresh.id;
    });
    _saveConversations();
  }

  ThemeMode get _themeMode {
    switch (_settings.themeChoice) {
      case AppThemeChoice.light:
        return ThemeMode.light;
      case AppThemeChoice.dark:
        return ThemeMode.dark;
      case AppThemeChoice.system:
        return ThemeMode.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'بوت الذكاء الاصطناعي',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF0E7490),
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF22D3EE),
        brightness: Brightness.dark,
      ),
      home: _loaded
          ? ChatScreen(
              settings: _settings,
              conversations: _conversations,
              activeConversationId: _activeConversationId,
              onSettingsChanged: _saveSettings,
              onConversationsChanged: _saveConversations,
              onSelectConversation: _selectConversation,
              onNewConversation: _newConversation,
              onDeleteConversation: _deleteConversation,
              onClearAllConversations: _clearAllConversations,
            )
          : const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
    );
  }
}
