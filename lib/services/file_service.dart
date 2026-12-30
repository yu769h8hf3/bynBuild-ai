import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
import '../models.dart';

class FileService {
  final ImagePicker _imagePicker = ImagePicker();
  final _uuid = const Uuid();

  Future<AttachmentItem?> pickImage(ImageSource source) async {
    final picked = await _imagePicker.pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85,
    );
    if (picked == null) return null;

    final file = File(picked.path);
    final bytes = await file.readAsBytes();
    final ext = picked.path.split('.').last.toLowerCase();
    final mime = switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      _ => 'image/jpeg',
    };

    return AttachmentItem(
      id: _uuid.v4(),
      name: picked.name.isNotEmpty ? picked.name : 'image.$ext',
      mimeType: mime,
      path: picked.path,
      isImage: true,
      sizeBytes: bytes.length,
      createdAt: DateTime.now(),
      base64Data: base64Encode(bytes),
    );
  }

  Future<AttachmentItem?> pickDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'pdf',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'csv',
        'txt',
        'md',
        'json',
        'html',
        'css',
        'js',
        'ts',
        'py',
        'dart',
        'kt',
        'java',
        'swift',
        'xml',
        'yaml',
        'yml',
      ],
      withData: false,
    );
    if (result == null || result.files.isEmpty) return null;
    final pf = result.files.first;
    final path = pf.path;
    if (path == null) return null;

    final file = File(path);
    final bytes = await file.readAsBytes();
    final ext = (pf.extension ?? path.split('.').last).toLowerCase();
    final mime = _mimeFromExtension(ext);

    String? extractedText;
    String? base64Data;

    if (ext == 'pdf') {
      if (bytes.length <= 15 * 1024 * 1024) {
        base64Data = base64Encode(bytes);
      } else {
        extractedText =
            '[ملف PDF كبير الحجم (${formatBytes(bytes.length)}) — يُرجى إرسال ملف أصغر من 15MB للتحليل المباشر.]';
      }
    } else if (ext == 'docx') {
      extractedText = _extractDocxText(bytes);
    } else if (ext == 'xlsx') {
      extractedText = _extractXlsxText(bytes);
    } else if (ext == 'doc' || ext == 'xls') {
      extractedText =
          '[تنسيق .$ext القديم لا يُقرأ نصياً محلياً. يُفضّل تحويل الملف إلى .docx أو .xlsx أو PDF لإرساله بالكامل.]';
    } else {
      extractedText = utf8.decode(bytes, allowMalformed: true);
    }

    if (extractedText != null && extractedText.length > 60000) {
      extractedText =
          '${extractedText.substring(0, 60000)}\n\n...[تم اقتطاع بقية النص لطول الملف]';
    }

    return AttachmentItem(
      id: _uuid.v4(),
      name: pf.name,
      mimeType: mime,
      path: path,
      isImage: false,
      sizeBytes: bytes.length,
      createdAt: DateTime.now(),
      extractedText: extractedText,
      base64Data: base64Data,
    );
  }

  String _mimeFromExtension(String ext) {
    return switch (ext) {
      'pdf' => 'application/pdf',
      'docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'doc' => 'application/msword',
      'xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'xls' => 'application/vnd.ms-excel',
      'csv' => 'text/csv',
      'json' => 'application/json',
      'html' => 'text/html',
      'md' => 'text/markdown',
      _ => 'text/plain',
    };
  }

  String _extractDocxText(List<int> bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final docFile = archive.files.firstWhere(
        (f) => f.name == 'word/document.xml',
        orElse: () => ArchiveFile('empty', 0, []),
      );
      if (docFile.size == 0) {
        return '[لم يتم العثور على نص داخل ملف Word]';
      }
      final xml = utf8.decode(docFile.content as List<int>, allowMalformed: true);
      return xml
          .replaceAll(RegExp(r'</w:p>'), '\n')
          .replaceAll(RegExp(r'<w:tab/>'), '\t')
          .replaceAll(RegExp(r'<[^>]+>'), '')
          .replaceAll('&amp;', '&')
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>')
          .replaceAll('&quot;', '"')
          .trim();
    } catch (_) {
      return '[تعذر قراءة محتوى ملف Word]';
    }
  }

  String _extractXlsxText(List<int> bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final sharedStrings = <String>[];
      final ssFile = archive.files.where(
        (f) => f.name == 'xl/sharedStrings.xml',
      );
      if (ssFile.isNotEmpty) {
        final ssXml =
            utf8.decode(ssFile.first.content as List<int>, allowMalformed: true);
        final matches = RegExp(r'<si>.*?</si>', dotAll: true).allMatches(ssXml);
        for (final m in matches) {
          final text = m
              .group(0)!
              .replaceAll(RegExp(r'<[^>]+>'), '')
              .replaceAll('&amp;', '&')
              .replaceAll('&lt;', '<')
              .replaceAll('&gt;', '>');
          sharedStrings.add(text);
        }
      }

      final buffer = StringBuffer();
      final sheets = archive.files
          .where((f) => f.name.startsWith('xl/worksheets/sheet') && f.name.endsWith('.xml'))
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));

      for (final sheet in sheets) {
        buffer.writeln('--- ${sheet.name} ---');
        final xml =
            utf8.decode(sheet.content as List<int>, allowMalformed: true);
        final rows = RegExp(r'<row[^>]*>.*?</row>', dotAll: true).allMatches(xml);
        for (final row in rows) {
          final cells = RegExp(
            r'<c([^>]*)>.*?<v>(.*?)</v>.*?</c>',
            dotAll: true,
          ).allMatches(row.group(0)!);
          final values = <String>[];
          for (final c in cells) {
            final attrs = c.group(1) ?? '';
            final rawVal = c.group(2) ?? '';
            if (attrs.contains('t="s"')) {
              final idx = int.tryParse(rawVal);
              if (idx != null && idx >= 0 && idx < sharedStrings.length) {
                values.add(sharedStrings[idx]);
              } else {
                values.add(rawVal);
              }
            } else {
              values.add(rawVal);
            }
          }
          if (values.isNotEmpty) {
            buffer.writeln(values.join(' | '));
          }
        }
      }
      final result = buffer.toString().trim();
      return result.isEmpty ? '[ملف Excel فارغ]' : result;
    } catch (_) {
      return '[تعذر قراءة محتوى ملف Excel]';
    }
  }

  Future<void> exportAndShareText({
    required String content,
    required String filename,
  }) async {
    final dir = await getTemporaryDirectory();
    final safeName = filename.replaceAll(RegExp(r'[^\w\.\-]'), '_');
    final file = File('${dir.path}/$safeName');
    await file.writeAsString(content, encoding: utf8);
    await Share.shareXFiles([XFile(file.path)], text: safeName);
  }

  Future<void> exportAndShareHtmlReport({
    required String title,
    required String markdownContent,
  }) async {
    final escaped = markdownContent
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
    final html = '''<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
<title>$title</title>
<style>
  body { font-family: system-ui, -apple-system, sans-serif; line-height: 1.8; color: #1e293b; max-width: 820px; margin: 24px auto; padding: 24px; background: #f8fafc; }
  .card { background: #ffffff; border-radius: 14px; padding: 24px; box-shadow: 0 4px 20px rgba(0,0,0,0.06); }
  h1 { color: #4f46e5; margin-top: 0; font-size: 22px; }
  pre { white-space: pre-wrap; word-wrap: break-word; font-family: inherit; font-size: 15px; }
  @media print { body { background: #fff; margin: 0; } .card { box-shadow: none; } }
</style>
</head>
<body>
  <div class="card">
    <h1>$title</h1>
    <pre>$escaped</pre>
  </div>
</body>
</html>''';
    await exportAndShareText(
      content: html,
      filename: 'ai_report_${DateTime.now().millisecondsSinceEpoch}.html',
    );
  }

  Future<void> exportCodeProjectZip(List<GeneratedCodeFile> files) async {
    final archive = Archive();
    for (final f in files) {
      final data = utf8.encode(f.content);
      archive.addFile(ArchiveFile(f.filename, data.length, data));
    }
    final zipBytes = ZipEncoder().encode(archive);
    if (zipBytes == null) {
      throw Exception('فشل إنشاء ملف ZIP');
    }
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/ai_project_${DateTime.now().millisecondsSinceEpoch}.zip',
    );
    await file.writeAsBytes(zipBytes);
    await Share.shareXFiles([XFile(file.path)], text: 'مشروع برمجي من المساعد الذكي');
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
