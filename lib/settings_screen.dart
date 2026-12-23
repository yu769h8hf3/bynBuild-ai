import 'package:flutter/material.dart';

import 'models.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.initialSettings,
    required this.onSave,
  });

  final BotSettings initialSettings;
  final Future<void> Function(BotSettings settings) onSave;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late AiProvider _provider;
  late AppThemeChoice _themeChoice;
  late TextEditingController _apiKeyController;
  late TextEditingController _modelController;
  late TextEditingController _baseUrlController;
  late TextEditingController _systemPromptController;
  bool _obscureKey = true;
  bool _saving = false;

  static const List<String> _geminiModels = [
    'gemini-2.0-flash',
    'gemini-1.5-flash',
    'gemini-1.5-pro',
  ];

  static const List<String> _openAiModels = [
    'gpt-4o-mini',
    'gpt-4o',
    'llama-3.3-70b-versatile',
  ];

  @override
  void initState() {
    super.initState();
    final s = widget.initialSettings;
    _provider = s.provider;
    _themeChoice = s.themeChoice;
    _apiKeyController = TextEditingController(text: s.apiKey);
    _modelController = TextEditingController(text: s.model);
    _baseUrlController = TextEditingController(text: s.baseUrl);
    _systemPromptController = TextEditingController(text: s.systemPrompt);
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _modelController.dispose();
    _baseUrlController.dispose();
    _systemPromptController.dispose();
    super.dispose();
  }

  void _onProviderChanged(AiProvider value) {
    setState(() {
      _provider = value;
      final currentModel = _modelController.text.trim();
      if (value == AiProvider.gemini && !_geminiModels.contains(currentModel)) {
        _modelController.text = _geminiModels.first;
      } else if (value == AiProvider.openaiCompatible &&
          _geminiModels.contains(currentModel)) {
        _modelController.text = _openAiModels.first;
      }
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final updated = BotSettings(
      provider: _provider,
      apiKey: _apiKeyController.text.trim(),
      model: _modelController.text.trim(),
      baseUrl: _baseUrlController.text.trim(),
      systemPrompt: _systemPromptController.text.trim(),
      themeChoice: _themeChoice,
    );

    await widget.onSave(updated);

    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تم حفظ الإعدادات بنجاح')),
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final presets = _provider == AiProvider.gemini ? _geminiModels : _openAiModels;

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'مزوّد الذكاء الاصطناعي',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            SegmentedButton<AiProvider>(
              segments: const [
                ButtonSegment(
                  value: AiProvider.gemini,
                  label: Text('Google Gemini'),
                  icon: Icon(Icons.auto_awesome),
                ),
                ButtonSegment(
                  value: AiProvider.openaiCompatible,
                  label: Text('OpenAI / متوافق'),
                  icon: Icon(Icons.hub_outlined),
                ),
              ],
              selected: {_provider},
              onSelectionChanged: (set) => _onProviderChanged(set.first),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _apiKeyController,
              obscureText: _obscureKey,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'مفتاح API',
                hintText: _provider == AiProvider.gemini ? 'AIza...' : 'sk-...',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.key_outlined),
                suffixIcon: IconButton(
                  tooltip: _obscureKey ? 'إظهار المفتاح' : 'إخفاء المفتاح',
                  icon: Icon(_obscureKey ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'يرجى إدخال مفتاح API';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withOpacity(0.6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _provider == AiProvider.gemini
                    ? 'يُحفظ المفتاح محليًا على جهازك فقط. يمكنك الحصول على مفتاح مجاني من Google AI Studio (aistudio.google.com).'
                    : 'يُحفظ المفتاح محليًا على جهازك فقط. يمكنك استخدام OpenAI أو Groq أو OpenRouter أو أي خادم متوافق.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 16),
            if (_provider == AiProvider.openaiCompatible) ...[
              TextFormField(
                controller: _baseUrlController,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'رابط الخادم (Base URL)',
                  hintText: 'https://api.openai.com/v1',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.link),
                ),
                validator: (val) {
                  if (_provider != AiProvider.openaiCompatible) return null;
                  final v = val?.trim() ?? '';
                  final uri = Uri.tryParse(v);
                  if (v.isEmpty || uri == null || !uri.hasScheme || !uri.hasAuthority) {
                    return 'أدخل رابطًا صالحًا يبدأ بـ https://';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _modelController,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'اسم النموذج (Model)',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.memory_outlined),
              ),
              validator: (val) {
                if (val == null || val.trim().isEmpty) {
                  return 'يرجى تحديد اسم النموذج';
                }
                return null;
              },
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: presets
                  .map(
                    (m) => ActionChip(
                      label: Text(m, textDirection: TextDirection.ltr),
                      onPressed: () => setState(() => _modelController.text = m),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _systemPromptController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'تعليمات النظام للبوت',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'المظهر',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            SegmentedButton<AppThemeChoice>(
              segments: const [
                ButtonSegment(
                  value: AppThemeChoice.system,
                  label: Text('النظام'),
                  icon: Icon(Icons.brightness_auto),
                ),
                ButtonSegment(
                  value: AppThemeChoice.light,
                  label: Text('فاتح'),
                  icon: Icon(Icons.light_mode_outlined),
                ),
                ButtonSegment(
                  value: AppThemeChoice.dark,
                  label: Text('داكن'),
                  icon: Icon(Icons.dark_mode_outlined),
                ),
              ],
              selected: {_themeChoice},
              onSelectionChanged: (set) => setState(() => _themeChoice = set.first),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('حفظ الإعدادات'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
