import 'dart:async';

import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';

/// Stand-in for the native just_audio backend.
///
/// Loading is instant, every episode lasts [duration], and the position
/// only moves on seek (no wall-clock playback), so tests are deterministic.
class FakeJustAudioPlatform extends JustAudioPlatform {
  FakeJustAudioPlatform({this.duration = const Duration(minutes: 30)});

  final Duration duration;
  final players = <FakeAudioPlayerPlatform>[];

  FakeAudioPlayerPlatform get player => players.single;

  @override
  Future<AudioPlayerPlatform> init(InitRequest request) async {
    final player = FakeAudioPlayerPlatform(request.id, duration);
    players.add(player);
    return player;
  }

  @override
  Future<DisposePlayerResponse> disposePlayer(
    DisposePlayerRequest request,
  ) async => DisposePlayerResponse();
}

class FakeAudioPlayerPlatform extends AudioPlayerPlatform {
  FakeAudioPlayerPlatform(super.id, this.duration);

  final Duration duration;
  final _events = StreamController<PlaybackEventMessage>.broadcast();

  /// Every load, in order: (audio URL, initial position).
  final loads = <(String, Duration?)>[];

  /// HTTP headers the player was asked to send, per load.
  final loadHeaders = <Map<String, String>?>[];
  Duration _position = Duration.zero;
  ProcessingStateMessage _state = ProcessingStateMessage.idle;

  /// Where the player is: moves on load and seek only.
  Duration get position => _position;

  @override
  Stream<PlaybackEventMessage> get playbackEventMessageStream => _events.stream;

  /// Simulates reaching the end of the episode.
  void complete() {
    _position = duration;
    _emit(ProcessingStateMessage.completed);
  }

  /// Simulates an error while playing (a connection lost): the native
  /// player stops, and reports the error in its event.
  void fail({int code = 0, String message = 'Source error'}) =>
      _emit(ProcessingStateMessage.idle, code: code, message: message);

  void _emit(ProcessingStateMessage state, {int? code, String? message}) {
    _state = state;
    _events.add(
      PlaybackEventMessage(
        errorCode: code,
        errorMessage: message,
        processingState: state,
        updateTime: DateTime.now(),
        updatePosition: _position,
        bufferedPosition: duration,
        duration: duration,
        icyMetadata: null,
        currentIndex: 0,
        androidAudioSessionId: null,
      ),
    );
  }

  @override
  Future<LoadResponse> load(LoadRequest request) async {
    final source = _uriSourceOf(request.audioSourceMessage);
    loads.add((source.uri, request.initialPosition));
    loadHeaders.add(source.headers);
    _position = request.initialPosition ?? Duration.zero;
    _emit(ProcessingStateMessage.ready);
    return LoadResponse(duration: duration);
  }

  static UriAudioSourceMessage _uriSourceOf(AudioSourceMessage message) =>
      switch (message) {
        UriAudioSourceMessage() => message,
        ConcatenatingAudioSourceMessage(:final children) => _uriSourceOf(
          children.single,
        ),
        _ => throw UnsupportedError('${message.runtimeType}'),
      };

  @override
  Future<PlayResponse> play(PlayRequest request) async => PlayResponse();

  @override
  Future<PauseResponse> pause(PauseRequest request) async => PauseResponse();

  @override
  Future<SeekResponse> seek(SeekRequest request) async {
    _position = request.position ?? Duration.zero;
    _emit(
      _state == ProcessingStateMessage.completed
          ? ProcessingStateMessage.ready
          : _state,
    );
    return SeekResponse();
  }

  @override
  Future<SetVolumeResponse> setVolume(SetVolumeRequest request) async =>
      SetVolumeResponse();

  @override
  Future<SetSpeedResponse> setSpeed(SetSpeedRequest request) async =>
      SetSpeedResponse();

  @override
  Future<SetLoopModeResponse> setLoopMode(SetLoopModeRequest request) async =>
      SetLoopModeResponse();

  @override
  Future<SetShuffleModeResponse> setShuffleMode(
    SetShuffleModeRequest request,
  ) async => SetShuffleModeResponse();

  @override
  Future<SetAndroidAudioAttributesResponse> setAndroidAudioAttributes(
    SetAndroidAudioAttributesRequest request,
  ) async => SetAndroidAudioAttributesResponse();

  @override
  Future<DisposeResponse> dispose(DisposeRequest request) async {
    await _events.close();
    return DisposeResponse();
  }
}
