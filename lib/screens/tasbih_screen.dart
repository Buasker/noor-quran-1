import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../state/settings_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/motion.dart';

class TasbihScreen extends StatefulWidget {
  const TasbihScreen({super.key});

  @override
  State<TasbihScreen> createState() => _TasbihScreenState();
}

class _TasbihScreenState extends State<TasbihScreen> {
  final SpeechToText _speech = SpeechToText();
  bool _speechAvailable = false;
  bool _isListening = false;
  String _currentDhikr = 'سُبْحَانَ اللّٰهِ';
  String _lastRecognizedText = '';
  int _processedMatches = 0;

  static const _dhikrPatterns = <String, List<String>>{
    'سُبْحَانَ اللّٰهِ': ['سبحان الله'],
    'اَلْحَمْدُ لِلّٰهِ': ['الحمد لله', 'الحمدلله'],
    'اَللّٰهُ أَكْبَرُ': ['الله اكبر'],
    'أَسْتَغْفِرُ اللّٰهَ الْعَظِيمَ': ['استغفر الله العظيم', 'استغفر الله'],
    'لَا إِلٰهَ إِلَّا اللّٰهُ': ['لا اله الا الله'],
    'لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللّٰهِ': ['لا حول ولا قوه الا بالله'],
  };

  @override
  void initState() {
    super.initState();
    _initSpeech();
  }

  Future<void> _initSpeech() async {
    final available = await _speech.initialize(
      onStatus: (status) {
        if ((status == 'done' || status == 'notListening') && _isListening) {
          _restartListening();
        }
      },
      onError: (_) {
        if (_isListening) {
          Future.delayed(const Duration(milliseconds: 500), _restartListening);
        }
      },
    );
    if (mounted) {
      setState(() => _speechAvailable = available);
    }
  }

  Future<void> _toggleListening() async {
    if (!_speechAvailable) {
      await _initSpeech();
      if (!_speechAvailable) return;
    }

    if (_isListening) {
      setState(() => _isListening = false);
      await _speech.stop();
    } else {
      setState(() {
        _isListening = true;
        _processedMatches = 0;
        _lastRecognizedText = '';
      });
      await _startListeningSession();
    }
  }

  Future<void> _startListeningSession() async {
    if (!_isListening || !mounted) return;
    _processedMatches = 0;

    await _speech.listen(
      localeId: 'ar-SA',
      listenMode: ListenMode.dictation,
      partialResults: true,
      onResult: (result) {
        if (!mounted || !_isListening) return;
        _processSpokenText(result.recognizedWords);
        if (result.finalResult) {
          _processedMatches = 0;
        }
      },
    );
  }

  Future<void> _restartListening() async {
    if (!_isListening || !mounted) return;
    await Future.delayed(const Duration(milliseconds: 200));
    if (_isListening && !_speech.isListening) {
      await _startListeningSession();
    }
  }

  String _normalizeArabic(String input) {
    return input
        .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '') // إزالة التشكيل
        .replaceAll(RegExp(r'[أإآٱ]'), 'ا') // توحيد الألف
        .replaceAll('ة', 'ه') // توحيد التاء المربوطة
        .replaceAll('ى', 'ي') // توحيد الياء
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  void _processSpokenText(String rawText) {
    final normalized = _normalizeArabic(rawText);
    if (normalized.isEmpty) return;

    setState(() => _lastRecognizedText = rawText);

    int totalHits = 0;
    String? detectedDhikr;

    _dhikrPatterns.forEach((displayPhrase, keywords) {
      for (final kw in keywords) {
        final matches = RegExp(kw).allMatches(normalized).length;
        if (matches > 0) {
          totalHits += matches;
          detectedDhikr = displayPhrase;
        }
      }
    });

    if (totalHits > _processedMatches && detectedDhikr != null) {
      final newCounts = totalHits - _processedMatches;
      _processedMatches = totalHits;

      final settings = context.read<SettingsProvider>();
      for (int i = 0; i < newCounts; i++) {
        settings.bumpTasbih();
      }

      if (settings.hapticsEnabled) {
        HapticFeedback.mediumImpact();
      }

      setState(() => _currentDhikr = detectedDhikr!);
    }
  }

  @override
  void dispose() {
    _isListening = false;
    _speech.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final scheme = Theme.of(context).colorScheme;
    final target = s.tasbihTarget;
    final count = s.tasbihCount;
    final progress = (count % target) / target;
    final done = count > 0 && count % target == 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text('المسبحة الصوتية'),
        actions: [
          IconButton(
            icon: const Icon(Icons.restart_alt_rounded),
            tooltip: 'تصفير العداد',
            onPressed: () => s.resetTasbih(),
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: Motion.med,
            child: Text(
              _currentDhikr,
              key: ValueKey(_currentDhikr),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: 40,
                color: AppColors.emerald,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _isListening
                ? 'جاري الاستماع... انطق الذكر ليتم عده تلقائياً'
                : (done ? 'اكتملت الدورة — اضغط للمتابعة' : 'اضغط على الدائرة أو شغّل الميكروفون للذكر'),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: scheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          if (_isListening && _lastRecognizedText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'المسموع: $_lastRecognizedText',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: scheme.primary),
              ),
            ),
          ],
          const Spacer(),
          Center(
            child: SizedBox(
              width: 282,
              height: 282,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 282,
                    height: 282,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: scheme.primary.withValues(alpha: 0.14),
                        width: 1,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 282,
                    height: 282,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: progress),
                      duration: Motion.med,
                      curve: Motion.curve,
                      builder: (_, v, __) => CircularProgressIndicator(
                        value: v,
                        strokeWidth: 11,
                        backgroundColor: scheme.surfaceContainerHighest,
                        valueColor: const AlwaysStoppedAnimation(AppColors.gold),
                        strokeCap: StrokeCap.round,
                      ),
                    ),
                  ),
                  PressScale(
                    scale: 0.94,
                    onTap: () {
                      if (s.hapticsEnabled) HapticFeedback.mediumImpact();
                      s.bumpTasbih();
                    },
                    child: Container(
                      width: 230,
                      height: 230,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.surfaceContainerLow,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$count',
                            style: const TextStyle(
                              fontSize: 64,
                              fontWeight: FontWeight.w800,
                              color: AppColors.emerald,
                            ),
                          ),
                          Text(
                            'الهدف: $target',
                            style: TextStyle(
                              fontSize: 13,
                              color: scheme.onSurface.withValues(alpha: 0.5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.only(bottom: 36),
            child: FilledButton.icon(
              onPressed: _toggleListening,
              style: FilledButton.styleFrom(
                backgroundColor: _isListening ? Colors.red.shade600 : AppColors.emerald,
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              ),
              icon: Icon(_isListening ? Icons.mic_off_rounded : Icons.mic_rounded),
              label: Text(
                _isListening ? 'إيقاف الاستماع الصوتي' : 'تفعيل التسبيح بالصوت',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
