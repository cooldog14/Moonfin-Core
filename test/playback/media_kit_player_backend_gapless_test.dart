import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jellyfin_preference/jellyfin_preference.dart';
import 'package:media_kit/media_kit.dart';
import 'package:moonfin/playback/media_kit_player_backend.dart';
import 'package:moonfin/preference/user_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Native extends Fake implements NativePlayer {
  final properties = <String, String>{};

  @override
  Future<void> setProperty(
    String property,
    String value, {
    bool waitForInitialization = true,
  }) async {
    properties[property] = value;
  }

  @override
  Future<String> getProperty(
    String property, {
    bool waitForInitialization = true,
  }) async => properties[property] ?? '';
}

class _Streams extends Fake implements PlayerStream {
  final playlistController = StreamController<Playlist>.broadcast(sync: true);

  @override
  Stream<Tracks> get tracks => const Stream.empty();
  @override
  Stream<VideoParams> get videoParams => const Stream.empty();
  @override
  Stream<Duration> get position => const Stream.empty();
  @override
  Stream<Playlist> get playlist => playlistController.stream;
}

class _Player extends Fake implements Player {
  @override
  final PlatformPlayer platform = _Native();
  @override
  final _Streams stream = _Streams();
  @override
  PlayerState state = const PlayerState();

  final added = <Media>[];
  final removed = <int>[];

  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}

  @override
  Future<void> add(Media media, {bool synchronized = true}) async {
    added.add(media);
    state = state.copyWith(
      playlist: Playlist([...state.playlist.medias, media]),
    );
  }

  @override
  Future<void> remove(int index, {bool synchronized = true}) async {
    removed.add(index);
    final medias = [...state.playlist.medias]..removeAt(index);
    state = state.copyWith(
      playlist: Playlist(medias, index: state.playlist.index),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Player player;
  late UserPreferences prefs;
  late MediaKitPlayerBackend backend;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final store = PreferenceStore();
    await store.init();
    prefs = UserPreferences(store);
    player = _Player();
    backend = MediaKitPlayerBackend.forTesting(player, prefs);
    await Future<void>.delayed(Duration.zero);
  });

  tearDown(() {
    backend.dispose();
    prefs.dispose();
  });

  test('queues the next track in mpv with gapless audio on', () async {
    await backend.enqueueGaplessNext({'url': 'https://example.test/b.flac'});

    expect(player.added.single.uri, 'https://example.test/b.flac');
    final native = player.platform as _Native;
    expect(native.properties['gapless-audio'], 'yes');
    expect(native.properties['prefetch-playlist'], 'yes');
  });

  test('fires once when mpv naturally advances to the queued track', () async {
    final advances = <int>[];
    final sub = backend.gaplessAdvanceStream.listen((_) => advances.add(1));
    addTearDown(sub.cancel);

    await backend.enqueueGaplessNext({'url': 'https://example.test/b.flac'});
    player.stream.playlistController.add(
      Playlist([
        Media('https://example.test/a.flac'),
        Media('https://example.test/b.flac'),
      ], index: 1),
    );
    await Future<void>.delayed(Duration.zero);
    expect(advances, hasLength(1));

    // A later playlist update at the same index must not advance again.
    player.stream.playlistController.add(
      Playlist([
        Media('https://example.test/a.flac'),
        Media('https://example.test/b.flac'),
      ], index: 1),
    );
    await Future<void>.delayed(Duration.zero);
    expect(advances, hasLength(1));
  });

  test('clearing removes the queued track only while it has not started', () async {
    await backend.enqueueGaplessNext({'url': 'https://example.test/b.flac'});
    player.state = player.state.copyWith(
      playlist: Playlist([
        Media('https://example.test/a.flac'),
        Media('https://example.test/b.flac'),
      ], index: 0),
    );

    await backend.clearGaplessNext();
    expect(player.removed, [1]);

    await backend.enqueueGaplessNext({'url': 'https://example.test/c.flac'});
    player.state = player.state.copyWith(
      playlist: Playlist([
        Media('https://example.test/a.flac'),
        Media('https://example.test/c.flac'),
      ], index: 1),
    );
    // Already playing the queued item: leave it alone.
    await backend.clearGaplessNext();
    expect(player.removed, [1]);
  });
}
