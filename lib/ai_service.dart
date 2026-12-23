import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

class AiServiceException implements Exception {
  AiServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

class AiService {
  static const Duration _timeout = Duration(seconds: 45);

  Future<String> sendMessage({
    required BotSettings settings,
    required List<ChatMessage> history,
  }) async {
    final apiKey = settings.apiKey.trim();
    if (apiKey.isEmpty) {
      throw AiServiceException('يرجى إدخال مفتاح API من الإعدادات أولًا.');
    }

    final validMessages = history.where((m) => !m.isError && m.content.trim().isNotEmpty).toList();
    if (validMessages.isEmpty) {
      throw AiServiceException('الرسالة فارغة.');
    }

    try {
      if (settings.provider == AiProvider.gemini) {
        return await _callGemini(settings, validMessages);
      } else {
        return await _callOpenAiCompatible(settings, validMessages);
      }
    } on AiServiceException {
      rethrow;
    } on SocketException {
      throw AiServiceException('لا يوجد اتصال بالإنترنت. تحقق من الشبكة وحاول مجددًا.');
    } on TimeoutException {
      throw AiServiceException('انتهت مهلة الاتصال بالخادم. حاول مرة أخرى.');
    } on FormatException {
      throw AiServiceException('تعذّرت قراءة استجابة الخادم.');
    } catch (e) {
      throw AiServiceException('حدث خطأ غير متوقع: $e');
    }
  }

  Future<String> _callGemini(BotSettings settings, List<ChatMessage> messages) async {
    final model = settings.model.trim().isEmpty ? 'gemini-2.0-flash' : settings.model.trim();
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=${Uri.encodeQueryComponent(settings.apiKey.trim())}',
    );

    final contents = messages
        .map(
          (m) => {
            'role': m.isUser ? 'user' : 'model',
            'parts': [
              {'text': m.content}
            ],
          },
        )
        .toList();

    final body = <String, dynamic>{
      'contents': contents,
    };

    if (settings.systemPrompt.trim().isNotEmpty) {
      body['system_instruction'] = {
        'parts': [
          {'text': settings.systemPrompt.trim()}
        ],
      };
    }

    final response = await http
        .post(
          uri,
          headers: {'Content-Type': 'application/json; charset=utf-8'},
          body: jsonEncode(body),
        )
        .timeout(_timeout);

    final data = _decodeJsonMap(response.bodyBytes);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final apiError = (data['error'] as Map<String, dynamic>?)?['message'] as String?;
      throw AiServiceException(_mapStatusMessage(response.statusCode, apiError));
    }

    final candidates = data['candidates'] as List<dynamic>?;
    if (candidates == null || candidates.isEmpty) {
      final blockReason = (data['promptFeedback'] as Map<String, dynamic>?)?['blockReason'];
      if (blockReason != null) {
        throw AiServiceException('لم يتم إنشاء رد بسبب سياسات الأمان ($blockReason).');
      }
      throw AiServiceException('لم يرجع النموذج أي نص.');
    }

    final firstCandidate = Map<String, dynamic>.from(candidates.first as Map);
    final content = firstCandidate['content'] as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>?;
    final buffer = StringBuffer();
    if (parts != null) {
      for (final part in parts) {
        if (part is Map && part['text'] is String) {
          buffer.write(part['text'] as String);
        }
      }
    }

    final reply = buffer.toString().trim();
    if (reply.isEmpty) {
      throw AiServiceException('الرد المستلم فارغ.');
    }
    return reply;
  }

  Future<String> _callOpenAiCompatible(BotSettings settings, List<ChatMessage> messages) async {
    var base = settings.baseUrl.trim();
    if (base.isEmpty) {
      base = 'https://api.openai.com/v1';
    }
    if (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    final endpoint = base.endsWith('/chat/completions') ? base : '$base/chat/completions';
    final uri = Uri.parse(endpoint);

    final apiMessages = <Map<String, String>>[];
    if (settings.systemPrompt.trim().isNotEmpty) {
      apiMessages.add({'role': 'system', 'content': settings.systemPrompt.trim()});
    }
    for (final m in messages) {
      apiMessages.add({
        'role': m.isUser ? 'user' : 'assistant',
        'content': m.content,
      });
    }

    final response = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json; charset=utf-8',
            'Authorization': 'Bearer ${settings.apiKey.trim()}',
          },
          body: jsonEncode({
            'model': settings.model.trim().isEmpty ? 'gpt-4o-mini' : settings.model.trim(),
            'messages': apiMessages,
          }),
        )
        .timeout(_timeout);

    final data = _decodeJsonMap(response.bodyBytes);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final apiError = (data['error'] as Map<String, dynamic>?)?['message'] as String?;
      throw AiServiceException(_mapStatusMessage(response.statusCode, apiError));
    }

    final choices = data['choices'] as List<dynamic>?;
    if (choices == null || choices.isEmpty) {
      throw AiServiceException('لم يرجع النموذج أي رد.');
    }

    final firstChoice = Map<String, dynamic>.from(choices.first as Map);
    final message = firstChoice['message'] as Map<String, dynamic>?;
    final reply = (message?['content'] as String? ?? '').trim();
    if (reply.isEmpty) {
      throw AiServiceException('الرد المستلم فارغ.');
    }
    return reply;
  }

  Map<String, dynamic> _decodeJsonMap(List<int> bodyBytes) {
    if (bodyBytes.isEmpty) return {};
    final text = utf8.decode(bodyBytes, allowMalformed: true);
    final decoded = jsonDecode(text);
    if (decoded is Map<String, dynamic>) return decoded;
    return {};
  }

  String _mapStatusMessage(int statusCode, String? serverMessage) {
    switch (statusCode) {
      case 400:
        return serverMessage?.isNotEmpty == true
            ? 'طلب غير صالح: $serverMessage'
            : 'طلب غير صالح. تحقق من اسم النموذج والإعدادات.';
      case 401:
      case 403:
        return 'مفتاح API غير صالح أو لا يملك صلاحية الوصول.';
      case 404:
        return 'النموذج أو الرابط غير موجود. تحقق من الإعدادات.';
      case 429:
        return 'تم تجاوز حد الطلبات المسموح حاليًا. انتظر قليلًا ثم حاول مجددًا.';
      default:
        return serverMessage?.isNotEmpty == true
            ? 'خطأ من الخادم ($statusCode): $serverMessage'
            : 'حدث خطأ في الاتصال بالخادم (رمز $statusCode).';
    }
  }
}
