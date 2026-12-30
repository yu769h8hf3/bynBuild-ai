import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models.dart';

class AiService {
  Future<String> sendMessage({
    required AppSettings settings,
    required List<ChatMessage> history,
    required String prompt,
    required AssistantMode mode,
    List<AttachmentItem> attachments = const [],
  }) async {
    final apiKey = settings.apiKey.trim();
    if (apiKey.isEmpty) {
      throw const AiException(
        'لم يتم إدخال مفتاح Gemini API بعد. افتح تبويب "الإعدادات" لإضافة مفتاحك المجاني من Google AI Studio.',
      );
    }

    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/${settings.model}:generateContent',
    );

    final contents = <Map<String, dynamic>>[];

    // Keep last 12 turns for fast & clean multi-turn context
    final recent = history.length > 12
        ? history.sublist(history.length - 12)
        : history;

    for (final msg in recent) {
      if (msg.isError || msg.text.trim().isEmpty) continue;
      contents.add({
        'role': msg.isUser ? 'user' : 'model',
        'parts': [
          {'text': msg.text},
        ],
      });
    }

    final currentParts = <Map<String, dynamic>>[];
    final promptBuffer = StringBuffer(prompt.trim());

    for (final att in attachments) {
      if (att.base64Data != null &&
          (att.isImage || att.mimeType == 'application/pdf')) {
        currentParts.add({
          'inline_data': {
            'mime_type': att.mimeType,
            'data': att.base64Data,
          },
        });
      } else if (att.extractedText != null && att.extractedText!.isNotEmpty) {
        promptBuffer.writeln('\n\n--- محتوى الملف: ${att.name} ---');
        promptBuffer.writeln(att.extractedText);
      }
    }

    final finalText = promptBuffer.toString().trim();
    currentParts.insert(0, {
      'text': finalText.isEmpty
          ? 'حلل المرفقات التالية بدقة واشرحها باللغة العربية.'
          : finalText,
    });

    contents.add({
      'role': 'user',
      'parts': currentParts,
    });

    final systemText =
        'اسمك "${settings.character.name}". ${mode.systemHint}';

    final body = jsonEncode({
      'system_instruction': {
        'parts': [
          {'text': systemText},
        ],
      },
      'contents': contents,
      'generationConfig': {
        'temperature': mode == AssistantMode.coding ? 0.3 : 0.7,
        'maxOutputTokens': 4096,
      },
    });

    http.Response response;
    try {
      response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': apiKey,
            },
            body: body,
          )
          .timeout(const Duration(seconds: 60));
    } on SocketException {
      throw const AiException(
        'لا يوجد اتصال بالإنترنت. تحقق من الشبكة وحاول مرة أخرى.',
      );
    } on TimeoutException {
      throw const AiException(
        'انتهت مهلة الاتصال بالخادم. حاول مرة أخرى أو أرسل ملفاً أصغر.',
      );
    } catch (e) {
      throw AiException('تعذر الاتصال بالمساعد: $e');
    }

    if (response.statusCode != 200) {
      String msg = 'خطأ من الخادم (${response.statusCode})';
      try {
        final err = jsonDecode(response.body) as Map<String, dynamic>;
        final detail = err['error']?['message']?.toString();
        if (detail != null && detail.isNotEmpty) {
          msg = '$msg: $detail';
        }
      } catch (_) {}
      if (response.statusCode == 400 || response.statusCode == 403 || response.statusCode == 401) {
        msg = 'مفتاح API غير صالح أو لم يتفعّل بعد (انتظر دقيقة للمفاتيح الجديدة).\n$msg';
      } else if (response.statusCode == 429) {
        msg = 'تم تجاوز حد الاستخدام المؤقت. انتظر قليلاً ثم أعد المحاولة.';
      }
      throw AiException(msg);
    }

    try {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final candidates = data['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) {
        throw const AiException('لم يُرجع النموذج أي رد. جرّب صياغة أخرى.');
      }
      final parts =
          candidates.first['content']?['parts'] as List<dynamic>? ?? [];
      final text = parts
          .map((p) => p['text']?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .join('\n')
          .trim();
      if (text.isEmpty) {
        throw const AiException('الرد فارغ. حاول مرة أخرى.');
      }
      return text;
    } on AiException {
      rethrow;
    } catch (_) {
      throw const AiException('تعذر قراءة رد المساعد.');
    }
  }

  /// Extracts code blocks from markdown text so coding projects can be exported as files or ZIP.
  static List<GeneratedCodeFile> extractCodeFiles(String markdown) {
    final regex = RegExp(r'```([a-zA-Z0-9_+\-]*)\n([\s\S]*?)```');
    final matches = regex.allMatches(markdown);
    final files = <GeneratedCodeFile>[];
    int index = 1;

    for (final m in matches) {
      final lang = (m.group(1) ?? 'txt').trim().toLowerCase();
      var code = (m.group(2) ?? '').trim();
      if (code.isEmpty) continue;

      String? filename;
      final firstLine = code.split('\n').first.trim();
      final marker = RegExp(
        r'^(?://|#|<!--|/\*)\s*FILE:\s*([^\s*<>]+)',
        caseSensitive: false,
      ).firstMatch(firstLine);
      if (marker != null) {
        filename = marker.group(1)?.trim();
        code = code.substring(code.indexOf('\n') + 1).trim();
      }

      if (filename == null || filename.isEmpty) {
        final ext = _extFromLang(lang);
        filename = 'file_$index.$ext';
      }
      files.add(GeneratedCodeFile(
        filename: filename,
        language: lang.isEmpty ? 'text' : lang,
        content: code,
      ));
      index++;
    }
    return files;
  }

  static String _extFromLang(String lang) {
    return switch (lang) {
      'dart' => 'dart',
      'kotlin' || 'kt' => 'kt',
      'java' => 'java',
      'swift' => 'swift',
      'python' || 'py' => 'py',
      'javascript' || 'js' => 'js',
      'typescript' || 'ts' => 'ts',
      'html' => 'html',
      'css' => 'css',
      'json' => 'json',
      'yaml' || 'yml' => 'yaml',
      'xml' => 'xml',
      'sql' => 'sql',
      'bash' || 'sh' => 'sh',
      'markdown' || 'md' => 'md',
      _ => 'txt',
    };
  }
}

class AiException implements Exception {
  final String message;
  const AiException(this.message);

  @override
  String toString() => message;
}
