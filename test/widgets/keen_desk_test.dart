import 'package:musly/services/keen_radio.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:musly/models/song.dart';
import 'package:musly/models/server_config.dart';
import 'package:musly/providers/player_provider.dart';
import 'package:musly/services/keen_catalog.dart';
import 'package:musly/services/keen_charts.dart';
import 'package:musly/screens/main/keen_desk.dart';

class _Player extends ChangeNotifier implements PlayerProvider {
  @override
  List<Song> queue = [];
  @override
  ChartStation? chartStation;
  @override
  bool get canTuneCharts => true;
  @override
  int get currentIndex => queue.isEmpty ? -1 : 0;
  @override
  Song? get currentSong => queue.firstOrNull;
  @override
  bool get isPlaying => false;
  @override
  bool get isLoading => false;
  @override
  bool get shuffleEnabled => false;
  @override
  RepeatMode get repeatMode => RepeatMode.off;
  @override
  Duration get position => Duration.zero;
  @override
  Duration get duration => Duration.zero;
  @override
  double get volume => 0.75;
  @override
  Future<void> playSong(Song song,
      {List<Song>? playlist,
      int? startIndex,
      Duration? initialPosition,
      ChartStation? station}) async {
    chartStation = station;
    queue = playlist ?? [song];
    notifyListeners();
  }

  @override
  Future<void> addAllToQueue(Iterable<Song> songs) async {
    queue.addAll(songs);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('paging deduplicates IDs and protects against repeated pages', () async {
    final song = Song(id: 'a', title: 'One');
    expect(
        await collectTracks(
            (i) async => i == 0 ? [song, song] : [], (_) {}, () => false),
        [song]);
    await expectLater(collectTracks((_) async => [song], (_) {}, () => false),
        throwsStateError);
  });
  testWidgets('browse 24k songs, search, enqueue and play a partial countdown',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 560);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final player = _Player();
    final index = KeenCatalog(List.generate(
        24000,
        (i) => Song(
            id: '$i',
            title: 'Track $i',
            artist: 'The Artist',
            year: 1991,
            suffix: 'flac')));
    final charts = matchCharts((
      [
        [
          'UK',
          '1991-01-01',
          '1',
          [
            [1, 'Artist', 'Track 2', 'abcdefghijk'],
            [2, 'Missing', 'Track 2', ''],
            [3, 'Artist', 'Track 7', '']
          ]
        ]
      ],
      index
    ));
    expect(
        charts.link(index.rows[2].song)?.queryParameters['v'], 'abcdefghijk');
    await tester.pumpWidget(ChangeNotifierProvider<PlayerProvider>.value(
        value: player,
        child: MaterialApp(
            home: KeenDesk(
                config: ServerConfig(
                    serverUrl: 'https://example.org',
                    username: '',
                    password: ''),
                classic: () {},
                initialCatalog: index,
                initialCharts: charts))));
    await tester.pumpAndSettle();
    expect(find.text('Track 23999'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.enterText(find.byType(TextField), '23999 Artist 1991');
    await tester.pumpAndSettle();
    expect(find.text('Track 23999'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyQ);
    await tester.pumpAndSettle();
    expect(player.queue.single.id, '1');
    await tester.tap(find.text('Radio'));
    await tester.pumpAndSettle();
    expect(find.text('Peak #3'), findsOneWidget);
    await tester.tap(find.text('New mix'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start radio'));
    await tester.pumpAndSettle();
    expect(player.chartStation?.name, 'UK + AU / All years');
    expect(player.queue.map((s) => s.id).toSet(), {'7', '2'});
    await tester.tap(find.text('Top 10s'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 10 matched in your library'), findsOneWidget);
    await tester.tap(find.textContaining('Play 10'));
    await tester.pumpAndSettle();
    expect(player.queue.map((s) => s.id), ['7', '2']);
    tester.view.physicalSize = const Size(1200, 760);
    await tester.pumpAndSettle();
    expect(find.text('Track 7'), findsWidgets);
  });
}
