import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:musly/models/song.dart';
import 'package:musly/providers/player_provider.dart';
import 'package:musly/services/audio_handler.dart';
import 'package:musly/services/jukebox_service.dart';
import 'package:musly/services/storage_service.dart';
import 'package:musly/services/subsonic_service.dart';
import 'package:musly/services/transcoding_service.dart';
import 'package:musly/services/upnp_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../bootstrap.dart';
import '../fake_just_audio_platform.dart';
import 'dart:math';
import 'package:musly/services/keen_charts.dart';
import 'package:musly/services/keen_radio.dart';
import '../test_helpers.dart';

void main() {
  initializeTestEnvironment();
  Song song(String id) => Song(
      id: id,
      title: 'Title $id',
      artist: 'Artist $id',
      path: 'C:/sample/$id.mp3',
      isLocal: true,
      duration: 120);
  final a = song('a'), b = song('b'), c = song('c');
  final archive = ChartArchive([
    ChartWeek('UK', '1991-01-05', 'uk1',
        [ChartSong(3, 'A', 'A', '', a), ChartSong(2, 'B', 'B', '', b)]),
    ChartWeek('AU', '1991-01-06', 'au1',
        [ChartSong(1, 'A', 'A', '', a), ChartSong(4, 'C', 'C', '', c)]),
    ChartWeek('UK', '1989-01-07', 'uk2', [ChartSong(5, 'C', 'C', '', c)])
  ], {});
  test('chart filters, peak position, weighted points and rotation boundaries',
      () {
    final mix = ChartStation(archive, 'UK + AU', '1991', random: Random(5));
    expect(mix.hits.length, 3);
    expect(mix.hits['a']!.peak, 1);
    expect(mix.hits['a']!.points, 18);
    expect(ChartStation(archive, 'UK', '1980s').hits.keys, ['c']);
    expect(ChartStation(archive, 'AU', '1990s').hits.keys, ['a', 'c']);
    var last = a;
    for (int i = 0; i < 100; i++) {
      final songs = mix.rotation(previous: last);
      expect(songs.first.id, isNot(last.id));
      expect(songs, unorderedEquals([a, b, c]));
      last = songs.last;
    }
  });
  test('Windows completion renews radio and an ordinary playlist exits it',
      () async {
    final audio = FakeJustAudioPlatform();
    JustAudioPlatform.instance = audio;
    SharedPreferences.setMockInitialValues({});
    final handler = MuslyAudioHandler();
    final player = PlayerProvider(
        SubsonicService(),
        StorageService(),
        FakeCastService(),
        UpnpService(),
        handler,
        JukeboxService(),
        TranscodingService());
    addTearDown(() async {
      await handler.player.stop();
      await pumpEventQueue();
      player.dispose();
    });
    final mix = ChartStation(archive, 'UK', '1991');
    await player.playSong(a, playlist: [a, b], startIndex: 0, station: mix);
    await pumpEventQueue();
    expect(player.chartStation, mix);
    await player.skipNext();
    await pumpEventQueue();
    expect(player.currentSong?.id, 'b');
    expect(player.hasNext, true);
    audio.player.complete(duration: const Duration(minutes: 2));
    await pumpEventQueue(times: 100);
    expect(player.currentSong?.id, 'a');
    expect(player.currentIndex, 0);
    expect(player.queue.length, 2);
    await player.playSong(c, playlist: [c], startIndex: 0);
    expect(player.chartStation, isNull);
  }, skip: !Platform.isWindows);
}
