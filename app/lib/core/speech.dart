import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_tts/flutter_tts.dart';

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
