import 'package:flutter/services.dart';

/// What the recogniser says while listening (M10, E-026).
sealed class SpeechEvent {
  const SpeechEvent();
}

/// Listening has started: the user can speak.
class SpeechReady extends SpeechEvent {
  const SpeechReady();
}

/// The words so far, replaced by the next partial or the final text.
class SpeechPartial extends SpeechEvent {
  const SpeechPartial(this.text);

  final String text;
}

/// The words heard, once the user stops speaking. Listening has ended.
class SpeechFinal extends SpeechEvent {
  const SpeechFinal(this.text);

  final String text;
}

/// Listening stopped without words. Listening has ended.
class SpeechFailed extends SpeechEvent {
  const SpeechFailed(this.reason);

  final SpeechFailure reason;
}

enum SpeechFailure {
  /// Nothing was heard, or nothing that made words.
  noMatch,

  /// The microphone permission was refused.
  permission,

  /// The phone's recogniser doesn't have the language yet.
  language,

  /// Anything else: busy, audio, or the recogniser stopped.
  other;

  /// From Android's `SpeechRecognizer.ERROR_*` codes.
  static SpeechFailure fromCode(int? code) => switch (code) {
    6 || 7 => noMatch, // ERROR_SPEECH_TIMEOUT, ERROR_NO_MATCH
    9 => permission, // ERROR_INSUFFICIENT_PERMISSIONS
    12 || 13 => language, // ERROR_LANGUAGE_NOT_SUPPORTED, _UNAVAILABLE
    _ => other,
  };
}

/// Speech to text with the phone's on-device recogniser only (E-026,
/// decision record 0012). Tests use a fake.
abstract interface class SpeechInput {
  /// Whether this phone has an on-device recogniser.
  Future<bool> available();

  /// Starts listening, asking for the microphone the first time. False when
  /// the user refuses or there's no recogniser. [hints] are names the
  /// recogniser should expect.
  Future<bool> start({List<String> hints = const []});

  /// Stops listening; the final words still arrive.
  Future<void> stop();

  /// Stops listening and drops what was heard.
  Future<void> cancel();

  Stream<SpeechEvent> get events;
}

/// Talks to `SpeechChannel.kt`.
class ChannelSpeechInput implements SpeechInput {
  ChannelSpeechInput();

  static const _methods = MethodChannel('sahai/speech');
  static const _events = EventChannel('sahai/speech/events');

  late final Stream<SpeechEvent> _stream = _events
      .receiveBroadcastStream()
      .map((raw) {
        final map = (raw as Map).cast<String, Object?>();
        final text = map['text'] as String? ?? '';
        return switch (map['type']) {
          'ready' => const SpeechReady(),
          'partial' => SpeechPartial(text),
          'final' => SpeechFinal(text),
          'error' => SpeechFailed(SpeechFailure.fromCode(map['code'] as int?)),
          _ => null,
        };
      })
      .where((e) => e != null)
      .cast<SpeechEvent>();

  @override
  Future<bool> available() async {
    try {
      return await _methods.invokeMethod<bool>('available') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> start({List<String> hints = const []}) async =>
      await _methods.invokeMethod<bool>('start', {'hints': hints}) ?? false;

  @override
  Future<void> stop() => _methods.invokeMethod<void>('stop');

  @override
  Future<void> cancel() => _methods.invokeMethod<void>('cancel');

  @override
  Stream<SpeechEvent> get events => _stream;
}
