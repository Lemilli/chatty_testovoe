import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'models.dart';

/// Text-to-speech for tutor replies. Exposes which message is playing and how far along it is,
/// so the Play pill can show progress and the avatar can pulse.
class Tts extends ChangeNotifier {
  Tts() {
    _tts.setStartHandler(() {});
    _tts.setCompletionHandler(_done);
    _tts.setCancelHandler(_done);
    _tts.setErrorHandler((_) => _done());
    _tts.setProgressHandler((text, start, end, word) {
      if (text.isEmpty) return;
      progress = (end / text.length).clamp(0.0, 1.0);
      notifyListeners();
    });
  }

  final _tts = FlutterTts();
  bool _configured = false;

  String? playingId;
  double progress = 0;

  bool isPlaying(String id) => playingId == id;

  Future<void> _configure() async {
    if (_configured) return;
    _configured = true;
    await _tts.setLanguage('en-US');
    await _tts.setSharedInstance(true);
    await _tts.awaitSpeakCompletion(false);
  }

  Future<void> speak(String id, String text, SpeechRate rate) async {
    await _configure();
    if (playingId != null) await _tts.stop();
    // Recording switches the audio session to "record"; make sure replies play through the speaker.
    await _tts.setIosAudioCategory(
      IosTextToSpeechAudioCategory.playAndRecord,
      [
        IosTextToSpeechAudioCategoryOptions.defaultToSpeaker,
        IosTextToSpeechAudioCategoryOptions.allowBluetooth,
        IosTextToSpeechAudioCategoryOptions.allowBluetoothA2DP,
      ],
      IosTextToSpeechAudioMode.spokenAudio,
    );
    await _tts.setSpeechRate(rate.iosRate);
    playingId = id;
    progress = 0;
    notifyListeners();
    await _tts.speak(text);
  }

  Future<void> toggle(String id, String text, SpeechRate rate) =>
      isPlaying(id) ? stop() : speak(id, text, rate);

  Future<void> stop() async {
    if (playingId == null) return;
    await _tts.stop();
    _done();
  }

  void _done() {
    playingId = null;
    progress = 0;
    notifyListeners();
  }
}

final ttsProvider = ChangeNotifierProvider<Tts>((ref) => Tts());

/// Speech-to-text for voice replies (Apple's recognizer, en-US).
class Stt {
  final _speech = SpeechToText();
  bool _ready = false;
  void Function(String error)? _onError;

  /// Returns false when the user denied mic/speech permission or recognition is unavailable.
  Future<bool> ensureReady() async {
    if (_ready) return true;
    _ready = await _speech.initialize(
      onError: (SpeechRecognitionError e) => _onError?.call(e.errorMsg),
      finalTimeout: const Duration(milliseconds: 800),
    );
    return _ready;
  }

  Future<void> start({
    required void Function(String text, bool isFinal) onText,
    required void Function(double level) onLevel,
    required void Function(String error) onError,
  }) async {
    _onError = onError;
    await _speech.listen(
      onResult: (r) => onText(r.recognizedWords, r.finalResult),
      onSoundLevelChange: onLevel,
      listenOptions: SpeechListenOptions(
        localeId: 'en_US',
        partialResults: true,
        listenMode: ListenMode.dictation,
        listenFor: const Duration(minutes: 2),
        pauseFor: const Duration(seconds: 30),
        autoPunctuation: true,
        cancelOnError: true,
      ),
    );
  }

  Future<void> stop() => _speech.stop();
  Future<void> cancel() => _speech.cancel();
}

final sttProvider = Provider<Stt>((ref) => Stt());
