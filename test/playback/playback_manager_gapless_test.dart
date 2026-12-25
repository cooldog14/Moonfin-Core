import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:moonfin/data/models/aggregated_item.dart';
import 'package:playback_core/playback_core.dart';

class _GaplessBackend extends Fake
    implements PlayerBackend, GaplessQueueBackend {
  final advances = StreamController<void>.broadcast(sync: true);
  final completions = StreamController<bool>.broadcast(sync: true);
  final playedUrls = <String>[];
  final queuedUrls = <String>[];
  Completer<void>? enqueueGate;
  int clearCalls = 0;

  @override
  bool get supportsGaplessQueue => true;

  @override
  Stream<void> get gaplessAdvanceStream => advances.stream;

  @override
  Future<void> enqueueGaplessNext(dynamic mediaPayload) async {
    queuedUrls.add((mediaPayload as Map)['url'].toString());
    await enqueueGate?.future;
  }

  @override
  Future<void> clearGaplessNext() async {
    clearCalls++;
  }

  @override
  Future<void> play(
    dynamic mediaItem, {
    Duration startPosition = Duration.zero,
  }) async {
    playedUrls.add((mediaItem as Map)['url'].toString());
  }

  @override
  Future<void> resume() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> seekTo(Duration position) async {}

  @override
  Duration get position => Duration.zero;

  @override
  Duration get duration => Duration.zero;

  @override
  Duration get buffer => Duration.zero;

  @override
  bool get isPlaying => true;

  @override
  bool get isBuffering => false;

  @override
  double get playbackSpeed => 1;

  @override
  Stream<Duration> get positionStream => const Stream.empty();

  @override
  Stream<Duration> get durationStream => const Stream.empty();

  @override
  Stream<Duration> get bufferStream => const Stream.empty();

  @override
  Stream<bool> get playingStream => const Stream.empty();

  @override
  Stream<bool> get bufferingStream => const Stream.empty();

  @override
  Stream<bool> get completedStream => completions.stream;

  @override
  Stream<Map<String, dynamic>>? get errorStream => null;

  @override
  bool get supportsRuntimeTrackSelection => false;

  @override
  bool get canRenderBitmapSubtitles => false;

  @override
  bool get requiresStartupMediaReadyCheck => false;

  @override
  bool get nativelyHandlesStartPosition => true;

  @override
  Map<String, dynamic> getDeviceProfile({
    bool useProgressiveTranscode = false,
  }) => <String, dynamic>{};

  @override
  Future<void> setPlaybackSpeed(double speed) async {}

  @override
  Future<void> setAudioTrack(int index) async {}

  @override
  Future<void> setSubtitleTrack(
    int index, {
    bool isBitmapSubtitle = false,
    String? subtitleCodec,
    bool isExternalSubtitle = false,
    String? externalSubtitleUrl,
  }) async {}

  @override
  Future<void> disableSubtitleTrack() async {}

  @override
  Future<void> waitForTracksReady() async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setAudioDelay(double seconds) async {}

  @override
  Future<void> setSubtitleDelay(double seconds) async {}

  @override
  Future<void> addExternalSubtitle(
    String url, {
    String? title,
    String? language,
    String? codec,
  }) async {}

  @override
  Future<void> configureSubtitleStyle({
    int? textColor,
    int? backgroundColor,
    int? strokeColor,
    double? fontSize,
    int? fontWeight,
    double? verticalOffset,
    double? strokeScale,
    int? shadowColor,
    double? shadowOffset,
    double? shadowBlur,
    String? fontFamily,
  }) async {}

  @override
  Future<void> setSubtitleRendererMode(SubtitleRendererMode mode) async {}

  @override
  void dispose() {
    advances.close();
    completions.close();
  }
}

class _TrackResolver extends MediaStreamResolver {
  @override
  Future<StreamResolutionResult> resolve(
    dynamic mediaItem, {
    Map<String, dynamic>? deviceProfile,
    int? maxStreamingBitrate,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    int? startTimeTicks,
    String? mediaSourceId,
    bool pinMediaSource = false,
    bool enableDirectPlay = true,
    bool enableDirectStream = true,
    bool enableTranscoding = true,
  }) async {
    final id = MediaStreamResolver.extractItemId(mediaItem);
    return StreamResolutionResult(
      streamUrl: 'https://example.test/$id.flac',
      mediaSourceId: 'src-$id',
      playSessionId: 'session-$id',
      playMethod: enableDirectPlay
          ? StreamPlayMethod.directPlay
          : StreamPlayMethod.transcode,
      mediaType: 'audio',
    );
  }
}

class _RecordingService extends Fake implements PlayerService {
  final started = <String>[];
  final stopped = <(String, Duration)>[];
  final progressQueues = <List<String>?>[];
  final progressRepeats = <String?>[];

  @override
  Future<void> onPlaybackStart(
    dynamic mediaItem,
    StreamResolutionResult resolution, {
    int? positionTicks,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
  }) async {
    started.add(MediaStreamResolver.extractItemId(mediaItem));
  }

  @override
  Future<void> onPlaybackProgress(
    dynamic mediaItem,
    StreamResolutionResult resolution,
    Duration position, {
    bool isPaused = false,
    int? audioStreamIndex,
    int? subtitleStreamIndex,
    int? volumeLevel,
    bool? isMuted,
    List<String>? nowPlayingQueue,
    String? repeatMode,
  }) async {
    progressQueues.add(nowPlayingQueue);
    progressRepeats.add(repeatMode);
  }

  @override
  Future<void> onPlaybackStop(
    dynamic mediaItem,
    StreamResolutionResult resolution,
    Duration position, {
    bool releaseLiveStream = true,
  }) async {
    stopped.add((MediaStreamResolver.extractItemId(mediaItem), position));
  }

  @override
  void dispose() {}
}

const _trackLength = Duration(minutes: 3);

AggregatedItem _track(String id, {String type = 'Audio'}) => AggregatedItem(
  id: id,
  serverId: 'srv',
  rawData: {
    'Id': id,
    'Type': type,
    'MediaType': 'Audio',
    'RunTimeTicks': _trackLength.inMicroseconds * 10,
  },
);

String _idOf(dynamic item) => MediaStreamResolver.extractItemId(item);

Future<void> _flush() async {
  for (var n = 0; n < 8; n++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late _GaplessBackend backend;
  late _RecordingService service;
  late PlaybackManager manager;
  var disposed = false;

  PlaybackManager setup() {
    disposed = false;
    backend = _GaplessBackend();
    service = _RecordingService();
    return PlaybackManager()
      ..setBackend(backend)
      ..setResolver(_TrackResolver())
      ..setPlayerService(service);
  }

  tearDown(() {
    if (!disposed) manager.dispose();
  });

  test('preloads the next direct-play music track', () async {
    manager = setup();
    await manager.playItems([_track('a'), _track('b')]);
    await _flush();

    expect(backend.playedUrls, ['https://example.test/a.flac']);
    expect(backend.queuedUrls, ['https://example.test/b.flac']);
  });

  test('does not preload video or transcoded items', () async {
    manager = setup();
    await manager.playItems([_track('a', type: 'Movie'), _track('b')]);
    await _flush();
    expect(backend.queuedUrls, isEmpty);
  });

  test('does not preload when the server must transcode', () async {
    final transcodeBackend = _GaplessBackend();
    final transcodeManager = PlaybackManager()
      ..setBackend(transcodeBackend)
      ..setResolver(_TrackResolver())
      ..setPlayerService(_RecordingService());
    addTearDown(transcodeManager.dispose);

    await transcodeManager.playItems(
      [_track('a'), _track('b')],
      enableDirectPlay: false,
      enableDirectStream: false,
    );
    await _flush();
    expect(transcodeBackend.queuedUrls, isEmpty);
  });

  test('natural advance moves the queue and session without reopening', () async {
    manager = setup();
    await manager.playItems([_track('a'), _track('b')]);
    await _flush();

    backend.advances.add(null);
    await _flush();

    expect(backend.playedUrls, ['https://example.test/a.flac']);
    expect(manager.queueService.currentIndex, 1);
    expect(_idOf(manager.queueService.currentItem), 'b');
    expect(service.started, ['a', 'b']);
    expect(service.stopped, [('a', _trackLength)]);
    expect(manager.state.position, Duration.zero);
    expect(manager.state.duration, _trackLength);
  });

  test('an advance during a pending enqueue still moves the queue', () async {
    manager = setup();
    backend.enqueueGate = Completer<void>();
    await manager.playItems([_track('a'), _track('b')]);
    await _flush();
    expect(backend.queuedUrls, ['https://example.test/b.flac']);

    backend.advances.add(null);
    await _flush();
    expect(manager.queueService.currentIndex, 1);
    expect(service.started, ['a', 'b']);

    backend.enqueueGate!.complete();
    await _flush();
    expect(manager.queueService.currentIndex, 1);
  });

  test('an end-of-file event on the queued track does not reopen it', () async {
    manager = setup();
    await manager.playItems([_track('a'), _track('b')]);
    await _flush();

    backend.completions.add(true);
    await _flush();
    expect(backend.playedUrls, ['https://example.test/a.flac']);
    expect(manager.queueService.currentIndex, 0);

    backend.advances.add(null);
    await _flush();
    expect(manager.queueService.currentIndex, 1);
    expect(backend.playedUrls, ['https://example.test/a.flac']);
  });

  test('clears a preloaded next when the queue changes', () async {
    manager = setup();
    await manager.playItems([_track('a'), _track('b')]);
    await _flush();
    expect(backend.queuedUrls, hasLength(1));

    manager.queueService.removeAt(1);
    await _flush();
    expect(backend.clearCalls, 1);
  });

  testWidgets('unanswered end-of-file falls back to normal auto-next', (
    tester,
  ) async {
    manager = setup();
    await manager.playItems([_track('a'), _track('b')]);
    await tester.pump();
    expect(backend.queuedUrls, hasLength(1));

    backend.completions.add(true);
    await tester.pump();
    expect(backend.playedUrls, ['https://example.test/a.flac']);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    await tester.pump();
    expect(manager.queueService.currentIndex, 1);
    expect(backend.playedUrls, [
      'https://example.test/a.flac',
      'https://example.test/b.flac',
    ]);
    disposed = true;
    manager.dispose();
  });

  testWidgets('video progress omits the music queue and repeat mode', (
    tester,
  ) async {
    manager = setup();
    await manager.playItems([
      _track('episode', type: 'Episode'),
      _track('next', type: 'Episode'),
    ]);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(service.progressQueues.last, isNull);
    expect(service.progressRepeats.last, isNull);
    disposed = true;
    manager.dispose();
  });

  testWidgets('progress reports the queue ids and repeat mode', (tester) async {
    manager = setup();
    await manager.playItems([_track('a'), _track('b')]);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();

    expect(service.progressQueues.last, ['a', 'b']);
    expect(service.progressRepeats.last, 'RepeatNone');

    manager.toggleRepeat();
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(service.progressRepeats.last, 'RepeatAll');
    disposed = true;
    manager.dispose();
  });
}
