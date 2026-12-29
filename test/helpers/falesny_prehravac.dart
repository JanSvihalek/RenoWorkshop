import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Přehrávač bez telefonu: pamatuje si, co se přehrávalo.
class FalesnyPrehravac extends VideoPlayerPlatform {
  final List<String?> adresy = [];
  final List<String> udalosti = [];

  /// Video se nepodaří otevřít.
  bool selze = false;

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    adresy.add(options.dataSource.uri);
    return adresy.length;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => selze
      ? Stream.error(PlatformException(code: 'nejde', message: 'nejde'))
      : Stream.value(
          VideoEvent(
            eventType: VideoEventType.initialized,
            duration: const Duration(seconds: 18),
            size: const Size(1280, 720),
          ),
        );

  @override
  Future<void> play(int playerId) async => udalosti.add('hraje $playerId');

  @override
  Future<void> pause(int playerId) async => udalosti.add('stojí $playerId');

  @override
  Future<void> dispose(int playerId) async => udalosti.add('konec $playerId');

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> setPreventsDisplaySleepDuringVideoPlayback(
    int playerId,
    bool preventsDisplaySleepDuringVideoPlayback,
  ) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const ColoredBox(color: Colors.blueGrey);
}
