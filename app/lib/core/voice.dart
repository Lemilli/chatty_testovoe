import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Events from a speech recognizer session.
sealed class VoiceEvent {
  const VoiceEvent();
}

/// The microphone is really open and the recognizer is listening.
class VoiceListening extends VoiceEvent {
  const VoiceListening();
}

class VoiceText extends VoiceEvent {
  const VoiceText(this.text, {this.isFinal = false});
  final String text;
  final bool isFinal;
}

/// Normalized input level, 0..1.
class VoiceLevel extends VoiceEvent {
  const VoiceLevel(this.level);
  final double level;
}

class VoiceError extends VoiceEvent {
  const VoiceError(this.failure, [this.detail = '']);
  final VoiceFailure failure;
  final String detail;
}

/// The recognizer has stopped (by itself or after stop/cancel). Always the last event of a session.
class VoiceDone extends VoiceEvent {
  const VoiceDone();
}

enum VoiceFailure {
  /// Microphone or speech recognition permission is denied.
  permission,

  /// Nothing recognizable was said.
  noSpeech,

  /// The audio session or the recognizer couldn't start (e.g. still busy with the previous session).
  busy,

  /// Apple's speech service couldn't be reached, or refused the request (rate limit, network).
  network,

  /// Recognition isn't available on this device / for English.
  unavailable,
}

/// Whether Chatty may use the microphone and speech recognition (voice input needs both).
enum MicAccess {
  /// Both allowed.
  granted,

  /// Not asked yet: tapping the mic shows the iOS prompts.
  notAsked,

  /// The learner said no to one of them. iOS never asks twice; only Settings can turn it back on.
  denied,

  /// Blocked by Screen Time or a device profile. The learner can't change it from the app.
  restricted,
}

/// A speech recognizer. Real one: Apple Speech via `speech_to_text`. Tests use a scripted fake.
abstract class SpeechInput {
  /// The current permission state, without prompting.
  Future<MicAccess> access();

  /// Opens Chatty's page in iOS Settings, where the microphone and speech recognition can be turned on.
  Future<void> openSettings();

  /// Asks for permissions on first use. False = denied or unavailable.
  Future<bool> ensureReady();

  /// Starts a session. Events are delivered to [onEvent] until [VoiceDone].
  Future<void> start(void Function(VoiceEvent event) onEvent);

  /// Stops listening and lets the recognizer deliver its final text.
  Future<void> stop();

  /// Stops listening and discards the result.
  Future<void> cancel();
}

class AppleSpeechInput implements SpeechInput {
  final _speech = SpeechToText();
  bool _ready = false;
  void Function(VoiceEvent)? _sink;
  Completer<void>? _listening;
  Completer<void>? _stopped;
  bool _doneSent = false;

  /// Bumped by every start() and cancel(): a start that was cancelled while it waited for the
  /// audio engine must not retry and reopen the mic.
  int _generation = 0;

  @override
  Future<MicAccess> access() async {
    try {
      // On iOS `denied` means "not asked yet"; a refusal is `permanentlyDenied`.
      final all = [await Permission.microphone.status, await Permission.speech.status];
      if (all.any((s) => s.isRestricted)) return MicAccess.restricted;
      if (all.any((s) => s.isPermanentlyDenied)) return MicAccess.denied;
      if (all.every((s) => s.isGranted || s.isLimited)) return MicAccess.granted;
      return MicAccess.notAsked;
    } catch (_) {
      return MicAccess.notAsked; // can't tell: let the recognizer ask
    }
  }

  @override
  Future<void> openSettings() async {
    await openAppSettings();
  }

  @override
  Future<bool> ensureReady() async {
    if (_ready) return true;
    try {
      _ready = await _speech.initialize(
        onError: _onError,
        onStatus: _onStatus,
        // How long to wait for the final result after stop().
        finalTimeout: const Duration(milliseconds: 900),
      );
    } catch (_) {
      _ready = false;
    }
    return _ready;
  }

  void _emit(VoiceEvent e) => _sink?.call(e);

  void _onStatus(String status) {
    if (status == SpeechToText.listeningStatus) {
      if (!(_listening?.isCompleted ?? true)) _listening!.complete();
      _emit(const VoiceListening());
    } else if (status == SpeechToText.doneStatus || status == SpeechToText.notListeningStatus) {
      if (!(_stopped?.isCompleted ?? true)) _stopped!.complete();
      if (status == SpeechToText.doneStatus && !_doneSent) {
        _doneSent = true;
        _emit(const VoiceDone());
      }
    }
  }

  void _onError(SpeechRecognitionError e) => _emit(VoiceError(mapError(e.errorMsg), e.errorMsg));

  /// iOS reports the input power in dBFS: about −60 in a quiet room, −10 when speaking loudly,
  /// and −∞ for digital silence. Map −55…−10 dB to 0…1.
  @visibleForTesting
  static double normalizeDb(double db) {
    if (!db.isFinite) return 0;
    return ((db + 55) / 45).clamp(0.0, 1.0);
  }

  @visibleForTesting
  static VoiceFailure mapError(String code) {
    if (code.contains('no_match') || code.contains('speech_timeout')) return VoiceFailure.noSpeech;
    if (code.contains('permission') || code.contains('not_authorized')) return VoiceFailure.permission;
    if (code.contains('network') || code.contains('server') || code.contains('retry') || code.contains('connection')) {
      return VoiceFailure.network;
    }
    if (code.contains('busy') ||
        code.contains('already_active') ||
        code.contains('listen_failed') ||
        code.contains('audio')) {
      return VoiceFailure.busy;
    }
    if (code.contains('language') || code.contains('assets') || code.contains('disabled')) {
      return VoiceFailure.unavailable;
    }
    return VoiceFailure.busy;
  }

  @override
  Future<void> start(void Function(VoiceEvent event) onEvent) async {
    // A previous session may still be finishing: wait for it, otherwise the plugin
    // silently refuses to start (the cause of "recording shows but nothing is recognized").
    if (_speech.isListening) {
      _stopped = Completer();
      await _speech.cancel();
      await _stopped!.future.timeout(const Duration(seconds: 1), onTimeout: () {});
    }
    _sink = onEvent;
    _doneSent = false;
    final generation = ++_generation;

    for (var attempt = 0; attempt < 2; attempt++) {
      if (generation != _generation) return; // cancelled meanwhile
      _listening = Completer();
      try {
        await _speech.listen(
          onResult: (r) => _emit(VoiceText(r.recognizedWords, isFinal: r.finalResult)),
          onSoundLevelChange: (db) => _emit(VoiceLevel(normalizeDb(db))),
          listenOptions: SpeechListenOptions(
            localeId: 'en_US',
            partialResults: true,
            listenMode: ListenMode.dictation,
            listenFor: const Duration(minutes: 2),
            pauseFor: const Duration(seconds: 20),
            autoPunctuation: true,
            cancelOnError: true,
          ),
        );
      } catch (e) {
        _emit(VoiceError(VoiceFailure.busy, '$e'));
        _emit(const VoiceDone());
        return;
      }
      // The plugin returns normally even when the audio engine fails to start; the only reliable
      // signal is the "listening" status.
      final started = await _listening!.future
          .then((_) => true)
          .timeout(const Duration(milliseconds: 2500), onTimeout: () => false);
      if (started || generation != _generation) return;
      await _speech.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 350));
      _doneSent = false;
    }
    _emit(const VoiceError(VoiceFailure.busy, 'did_not_start'));
    if (!_doneSent) {
      _doneSent = true;
      _emit(const VoiceDone());
    }
  }

  @override
  Future<void> stop() => _speech.stop();

  @override
  Future<void> cancel() {
    _generation++;
    return _speech.cancel();
  }
}

final speechInputProvider = Provider<SpeechInput>((ref) => AppleSpeechInput());

enum RecordingPhase { idle, starting, listening, finishing }

/// Drives the composer's recording UI from the recognizer's real state:
/// idle → starting → listening → finishing → idle. Anything unexpected ends in idle with a [VoiceFailure].
class VoiceRecorder extends ChangeNotifier {
  VoiceRecorder(this._input, {required this.onTranscript, required this.onFailure, this.maxSeconds = 120});

  final SpeechInput _input;
  final void Function(String text) onTranscript;
  final void Function(VoiceFailure failure) onFailure;
  final int maxSeconds;

  RecordingPhase phase = RecordingPhase.idle;
  String transcript = '';
  int seconds = 0;
  final List<double> levels = List.filled(28, 0);

  int _session = 0;
  Timer? _timer;
  Completer<void>? _finished;
  bool _disposed = false;

  bool get isActive => phase != RecordingPhase.idle;

  Future<void> start() async {
    if (isActive) return;
    final session = ++_session;
    phase = RecordingPhase.starting;
    transcript = '';
    seconds = 0;
    levels.fillRange(0, levels.length, 0);
    _notify();
    if (!await _input.ensureReady()) {
      if (session != _session) return;
      // Allowed but still not ready → the recognizer itself is unavailable (e.g. Siri & Dictation off).
      final allowed = await _input.access() == MicAccess.granted;
      _reset();
      onFailure(allowed ? VoiceFailure.unavailable : VoiceFailure.permission);
      return;
    }
    if (session != _session) return;
    await _input.start((e) => _onEvent(session, e));
    // The screen closed while the recognizer was starting: make sure the mic is off.
    // (✕ already cancelled the input itself, and a new recording may have started since.)
    if (_disposed) await _input.cancel();
  }

  void _onEvent(int session, VoiceEvent e) {
    if (session != _session || _disposed) return; // a late event from an earlier recording
    switch (e) {
      case VoiceListening():
        if (phase == RecordingPhase.starting) {
          phase = RecordingPhase.listening;
          _timer?.cancel();
          _timer = Timer.periodic(const Duration(seconds: 1), (_) {
            seconds++;
            _notify();
            if (seconds >= maxSeconds) done();
          });
          _notify();
        }
      case VoiceText(:final text):
        transcript = text;
        _notify();
      case VoiceLevel(:final level):
        if (phase == RecordingPhase.listening) {
          levels.removeAt(0);
          levels.add(level);
          _notify();
        }
      case VoiceError(:final failure):
        if (failure == VoiceFailure.noSpeech && transcript.trim().isNotEmpty) {
          _finish(); // silence after speaking — just wrap up
        } else {
          _cancelSession();
          onFailure(failure);
        }
      case VoiceDone():
        // Stopped on its own (pause, time limit) or after done(): deliver what we have.
        if (phase == RecordingPhase.starting) {
          _cancelSession();
          onFailure(VoiceFailure.busy);
        } else if (phase != RecordingPhase.idle) {
          _finish();
        }
    }
  }

  /// User tapped Done: stop and wait briefly for the final text.
  Future<void> done() async {
    if (phase != RecordingPhase.listening) return;
    phase = RecordingPhase.finishing;
    _timer?.cancel();
    _notify();
    _finished = Completer();
    await _input.stop();
    await _finished!.future.timeout(const Duration(milliseconds: 1500), onTimeout: _finish);
  }

  void _finish() {
    if (phase == RecordingPhase.idle || _disposed) return;
    final text = transcript.trim();
    _reset();
    if (!(_finished?.isCompleted ?? true)) _finished!.complete();
    if (text.isEmpty) {
      onFailure(VoiceFailure.noSpeech);
    } else {
      onTranscript(text);
    }
  }

  /// User tapped ✕.
  void cancel() {
    if (!isActive) return;
    _cancelSession();
  }

  void _cancelSession() {
    _session++;
    _input.cancel();
    _reset();
  }

  void _reset() {
    _timer?.cancel();
    phase = RecordingPhase.idle;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _session++; // a start() still awaiting the recognizer gives up instead of opening the mic
    _timer?.cancel();
    if (phase != RecordingPhase.idle) _input.cancel();
    super.dispose();
  }
}
