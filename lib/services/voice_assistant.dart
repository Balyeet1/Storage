import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Assistente de voz tap-to-speak (STT + TTS em pt-PT).
class VoiceAssistant {
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  bool _available = false;

  bool get isAvailable => _available;

  /// Inicializa o reconhecimento e configura o TTS para português.
  Future<bool> init() async {
    try {
      _available = await _speech.initialize(
        onError: (_) => _available = false,
        onStatus: (_) {},
      );
      await _tts.setLanguage('pt-PT');
      await _tts.setSpeechRate(0.48);
      await _tts.setPitch(1.0);
    } catch (_) {
      _available = false;
    }
    return _available;
  }

  /// Escuta uma frase e devolve o texto reconhecido.
  Future<String> listen() async {
    if (!_available) return '';
    final completer = Completer<String>();
    await _speech.listen(
      listenOptions: SpeechListenOptions(localeId: 'pt_PT'),
      onResult: (SpeechRecognitionResult result) {
        if (result.finalResult) {
          if (!completer.isCompleted) {
            completer.complete(result.recognizedWords);
          }
        }
      },
    );
    // Se não houver resultado final, devolve vazio ao fim do timeout.
    return completer.future.timeout(
      const Duration(seconds: 8),
      onTimeout: () => '',
    );
  }

  Future<void> stop() => _speech.stop();

  /// Lê o texto em voz alta.
  Future<void> speak(String text) async {
    try {
      await _tts.stop();
      await _tts.speak(text);
    } catch (_) {}
  }

  /// Remove palavras de pergunta comuns para extrair o item pesquisado.
  String extractKeyword(String phrase) {
    const stopWords = {
      'onde', 'está', 'esta', 'guardei', 'o', 'a', 'os', 'as', 'que', 'é',
      'e', 'meu', 'minha', 'meus', 'minhas', 'do', 'da', 'de', 'em', 'no',
      'na', 'por', 'para', 'um', 'uma', 'quero', 'saber', 'encontrar',
      'achar', 'localizar', 'diz', 'diga', 'me', 'qual',
    };
    return phrase
        .toLowerCase()
        .replaceAll(RegExp(r'[?!.,;:]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty && !stopWords.contains(t))
        .join(' ');
  }
}
