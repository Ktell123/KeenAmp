import 'keen_radio_dialog.dart';
import '../../services/keen_radio.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../../services/keen_charts.dart';

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/song.dart';
import '../../models/server_config.dart';
import '../../providers/player_provider.dart';
import '../../services/keen_catalog.dart';
import '../../services/subsonic_service.dart';
import '../settings/settings_screen.dart';

const _bg = Color(0xff10141b),
    _panel = Color(0xff191f29),
    _edge = Color(0xff2b3442),
    _ink = Color(0xffedf3fb),
    _muted = Color(0xffa2aec0),
    _mint = Color(0xff96f5b6),
    _blue = Color(0xff83c4ff);
const _mono = TextStyle(fontFamily: 'Consolas', fontSize: 13, color: _muted);
const _names = [
  'All tracks',
  'Favourites',
  '1980s',
  '1990s',
  'Extended & remixes',
  'Lossless',
  'Play queue'
];
const _icons = [
  Icons.library_music_outlined,
  Icons.star_outline,
  Icons.album_outlined,
  Icons.album_outlined,
  Icons.tune,
  Icons.graphic_eq,
  Icons.queue_music
];
String clock(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, "0")}';
Widget label(String s,
        {Color color = _ink, bool bold = false, double size = 13}) =>
    Text(s,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            color: color,
            fontSize: size,
            fontWeight: bold ? FontWeight.w600 : FontWeight.normal));
Widget tool(String tip, IconData icon, VoidCallback? action,
        {bool on = false, double size = 19}) =>
    IconButton(
        tooltip: tip,
        icon: Icon(icon, size: size),
        onPressed: action,
        color: on ? _mint : _ink,
        disabledColor: Colors.white24,
        visualDensity: VisualDensity.compact);

class KeenDesk extends StatefulWidget {
  final ServerConfig config;
  final VoidCallback classic;
  final KeenCatalog? initialCatalog;
  final ChartArchive? initialCharts;
  const KeenDesk(
      {this.initialCatalog,
      this.initialCharts,
      super.key,
      required this.config,
      required this.classic});
  @override
  State<KeenDesk> createState() => _Desk();
}

class _Desk extends State<KeenDesk> {
  final input = TextEditingController(),
      focus = FocusNode(),
      keys = FocusNode(),
      scroll = ScrollController();
  final count = ValueNotifier(0);
  final loader = CatalogLoader();
  KeenCatalog? catalog;
  ChartArchive? charts;
  bool matching = false;
  Future<void> linkCharts(KeenCatalog index) async {
    matching = true;
    try {
      final dir = File(Platform.resolvedExecutable).parent.path;
      final archive =
          await compute(readCharts, ('$dir/video20.json.gz', index));
      if (mounted && identical(index, catalog)) charts = archive;
    } catch (_) {/* The private archive is an optional local file. */} finally {
      if (mounted) setState(() => matching = false);
    }
  }

  Future<void> showRadio() async {
    final archive = charts;
    if (archive == null || archive.weeks.isEmpty) {
      showCharts();
      return;
    }
    if (!player.canTuneCharts) {
      message('Switch to Windows playback before starting KeenAmp Radio.');
      return;
    }
    final result = await showDialog<(ChartStation, List<Song>)>(
        context: context,
        builder: (_) => Theme(
            data: ThemeData.dark(useMaterial3: true),
            child:
                RadioDialog(archive, player.chartStation, player.currentSong)));
    if (!mounted || result == null || !player.canTuneCharts) return;
    final (station, lineup) = result;
    player.playSong(lineup.first,
        playlist: lineup, startIndex: 0, station: station);
    switchTo(Shelf.queue);
  }

  void showCharts() {
    final archive = charts;
    if (archive == null || archive.weeks.isEmpty) {
      message(loading || matching
          ? 'Matching Video20 charts…'
          : 'Place video20.json.gz beside KeenAmp.exe and refresh.');
      return;
    }
    showDialog<void>(
        context: context,
        builder: (_) => Theme(
            data: ThemeData.dark(useMaterial3: true),
            child: _Charts(archive, open, (songs) {
              if (player.shuffleEnabled) {
                player.toggleShuffle(forceValue: false);
              }
              player.playSong(songs.first, playlist: songs, startIndex: 0);
              switchTo(Shelf.queue);
            }, (s) => player.playSong(s, playlist: [s], startIndex: 0))));
  }

  void watch(Song s) => open(charts?.link(s) ?? videoSearch(s));
  List<Track> visible = [];
  Shelf shelf = Shelf.all;
  ColumnKey? sort;
  String? artist, album, albumName;
  bool reverse = false, loading = false, failed = false;
  int selected = 0;
  PlayerProvider get player => context.read<PlayerProvider>();
  bool get queue => shelf == Shelf.queue;
  int get length => queue ? player.queue.length : visible.length;
  Song at(int i) => queue ? player.queue[i] : visible[i].song;
  @override
  void initState() {
    super.initState();
    focus.onKeyEvent = (node, event) {
      if (event.logicalKey == LogicalKeyboardKey.arrowDown ||
          event.logicalKey == LogicalKeyboardKey.arrowUp) {
        return key(node, event);
      }
      return KeyEventResult.ignored;
    };
    if (widget.initialCatalog != null) {
      catalog = widget.initialCatalog;
      charts = widget.initialCharts;
      visible = catalog!.rows;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) refresh();
    });
  }

  @override
  void dispose() {
    loader.cancelled = true;
    focus.dispose();
    keys.dispose();
    input.dispose();
    scroll.dispose();
    count.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (loading) return;
    count.value = 0;
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final full = await loader
          .load(context.read<SubsonicService>(), widget.config, (snapshot) {
        if (mounted && catalog == null) {
          catalog = snapshot;
          filter();
        }
      }, (n) => count.value = n);
      if (!mounted) return;
      final id = !queue && selected < visible.length ? at(selected).id : null;
      catalog = full;
      linkCharts(full);
      filter(reset: false);
      if (id != null) {
        final i = visible.indexWhere((t) => t.song.id == id);
        if (i >= 0) selected = i;
      }
    } catch (_) {
      failed = true;
      if (mounted && catalog != null) linkCharts(catalog!);
    }
    if (mounted) setState(() => loading = false);
  }

  void filter({bool reset = true}) {
    if (!queue) {
      visible =
          catalog?.find(input.text, shelf, artist: artist, album: album) ?? [];
      final key = sort;
      if (key != null) {
        visible.sort((a, b) => reverse
            ? KeenCatalog.compare(b, a, key)
            : KeenCatalog.compare(a, b, key));
      }
    }
    selected = reset ? 0 : selected.clamp(0, length == 0 ? 0 : length - 1);
    if (reset && scroll.hasClients) scroll.jumpTo(0);
    setState(() {});
  }

  void switchTo(Shelf s) {
    shelf = s;
    artist = null;
    album = null;
    albumName = null;
    input.clear();
    sort = null;
    reverse = false;
    filter();
    keys.requestFocus();
    if (queue) jumpToCurrent();
  }

  void jumpToCurrent() {
    final i = queue
        ? player.currentIndex
        : visible.indexWhere((t) => t.song.id == player.currentSong?.id);
    if (i < 0) {
      if (!queue && player.currentSong != null) switchTo(Shelf.queue);
      return;
    }
    move(i);
  }

  void move(int i) {
    if (length == 0) return;
    setState(() => selected = i.clamp(0, length - 1));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scroll.hasClients) return;
      final y = selected * 34.0;
      final bottom = y + 34 - scroll.position.viewportDimension;
      if (y < scroll.offset || bottom > scroll.offset) {
        scroll.jumpTo((y < scroll.offset ? y : bottom)
            .clamp(0.0, scroll.position.maxScrollExtent));
      }
    });
  }

  void find() {
    if (queue) {
      switchTo(Shelf.all);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !queue) focus.requestFocus();
      });
      return;
    }
    focus.requestFocus();
    input.selection =
        TextSelection(baseOffset: 0, extentOffset: input.text.length);
  }

  void play(int i) {
    if (i < 0 || i >= length) return;
    keys.requestFocus();
    move(i);
    if (queue) {
      player.skipToIndex(i);
      return;
    }
    final songs = visible.map((t) => t.song).toList();
    player.playSong(songs[i], playlist: songs, startIndex: i);
  }

  void toggle() {
    if (player.currentSong != null) {
      player.togglePlayPause();
    } else {
      play(selected);
    }
  }

  void message(String s) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
          SnackBar(content: Text(s), duration: const Duration(seconds: 2)));
  }

  Future<void> open(Uri url) async {
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (mounted) message('Could not open the browser.');
  }

  void enqueue(Song s, bool next) {
    if (next) {
      player.addToQueueNext(s);
    } else {
      player.addAllToQueue([s]);
    }
    message(next ? 'Playing next · ${s.title}' : 'Added to queue · ${s.title}');
  }

  Future<void> menu(int i, Offset point) async {
    final s = at(i);
    final box = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final r = await showMenu<String>(
        context: context,
        position:
            RelativeRect.fromRect(point & Size.zero, Offset.zero & box.size),
        items: [
          const PopupMenuItem(value: 'play', child: Text('Play now')),
          if (!queue) ...[
            const PopupMenuItem(value: 'next', child: Text('Play next')),
            const PopupMenuItem(value: 'add', child: Text('Add to queue'))
          ],
          if (queue)
            const PopupMenuItem(
                value: 'remove', child: Text('Remove from queue')),
          if (s.artist != null)
            const PopupMenuItem(
                value: 'artist', child: Text('Show this artist')),
          if (s.albumId != null)
            const PopupMenuItem(value: 'album', child: Text('Show this album')),
          const PopupMenuItem(
              value: 'video', child: Text('Music video on YouTube')),
          const PopupMenuItem(
              value: 'copy', child: Text('Copy artist and title')),
        ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'play':
        if (i < length && at(i).id == s.id) play(i);
      case 'next':
        enqueue(s, true);
      case 'add':
        enqueue(s, false);
      case 'remove':
        if (queue && i < length && at(i).id == s.id) player.removeFromQueue(i);
      case 'artist':
        switchTo(Shelf.all);
        artist = s.artist;
        filter();
      case 'album':
        switchTo(Shelf.all);
        album = s.albumId;
        albumName = s.album;
        sort = ColumnKey.album;
        filter();
      case 'video':
        watch(s);
      case 'copy':
        Clipboard.setData(ClipboardData(
            text: [s.artist, s.title].whereType<String>().join(' — ')));
    }
  }

  KeyEventResult key(FocusNode node, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.keyF &&
        HardwareKeyboard.instance.isControlPressed) {
      find();
    } else if (k == LogicalKeyboardKey.escape) {
      if (input.text.isNotEmpty) {
        input.clear();
        filter();
      }
      keys.requestFocus();
    } else if (k == LogicalKeyboardKey.arrowDown) {
      move(selected + 1);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      move(selected - 1);
    } else if (k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter) {
      play(selected);
    } else if (focus.hasFocus) {
      return KeyEventResult.ignored;
    } else if (k == LogicalKeyboardKey.keyJ) {
      find();
    } else if (k == LogicalKeyboardKey.space) {
      if (e is KeyDownEvent) toggle();
    } else if (k == LogicalKeyboardKey.keyB) {
      player.skipNext();
    } else if (k == LogicalKeyboardKey.keyZ) {
      player.skipPrevious();
    } else if (k == LogicalKeyboardKey.home) {
      move(0);
    } else if (k == LogicalKeyboardKey.end) {
      move(length - 1);
    } else if (k == LogicalKeyboardKey.pageDown) {
      move(selected + 10);
    } else if (k == LogicalKeyboardKey.pageUp) {
      move(selected - 10);
    } else if (k == LogicalKeyboardKey.keyQ && selected < length && !queue) {
      enqueue(at(selected), false);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final status = context.select<PlayerProvider, (String?, int, int)>(
        (p) => (p.currentSong?.id, p.currentIndex, p.queue.length));
    final station =
        context.select<PlayerProvider, ChartStation?>((p) => p.chartStation);
    final compact = MediaQuery.sizeOf(context).width < 960;
    return Theme(
        data: ThemeData.dark(useMaterial3: true).copyWith(
            dividerColor: _edge,
            scaffoldBackgroundColor: _bg,
            colorScheme: const ColorScheme.dark(
                primary: _mint, surface: _panel, onSurface: _ink)),
        child: Scaffold(
            body: Focus(
                focusNode: keys,
                autofocus: true,
                onKeyEvent: key,
                child: Column(children: [
                  _Deck(
                      onToggle: toggle,
                      locate: jumpToCurrent,
                      video: () => watch(player.currentSong!)),
                  const Divider(height: 1, color: _edge),
                  Expanded(
                      child: Row(children: [
                    SizedBox(
                        width: compact ? 155 : 183,
                        child: Material(
                            color: _panel,
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 18, 8, 10),
                                      child: label('LIBRARY',
                                          color: _muted, bold: true, size: 11)),
                                  for (final s in Shelf.values)
                                    Material(
                                        color: s == shelf
                                            ? const Color(0xff2b4042)
                                            : Colors.transparent,
                                        child: InkWell(
                                            onTap: () => switchTo(s),
                                            child: Container(
                                                height: 36,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 12),
                                                decoration: BoxDecoration(
                                                    border: Border(
                                                        left: BorderSide(
                                                            color: s == shelf
                                                                ? _mint
                                                                : Colors
                                                                    .transparent,
                                                            width: 3))),
                                                child: Row(children: [
                                                  Icon(_icons[s.index],
                                                      size: 17,
                                                      color: s == shelf
                                                          ? _mint
                                                          : _muted),
                                                  const SizedBox(width: 9),
                                                  Expanded(
                                                      child: label(
                                                          _names[s.index],
                                                          color: s == shelf
                                                              ? _mint
                                                              : _ink)),
                                                  if (s == Shelf.queue &&
                                                      !compact)
                                                    label(number(status.$3),
                                                        color: _muted, size: 11)
                                                ])))),
                                  const Spacer(),
                                  for (final radio in [true, false])
                                    InkWell(
                                        onTap: radio ? showRadio : showCharts,
                                        child: SizedBox(
                                            height: 36,
                                            child: Row(children: [
                                              const SizedBox(width: 15),
                                              Icon(
                                                  radio
                                                      ? Icons.radio
                                                      : Icons.live_tv,
                                                  size: 17,
                                                  color: radio ? _mint : _blue),
                                              const SizedBox(width: 9),
                                              Expanded(
                                                  child: label(
                                                      radio
                                                          ? 'Radio'
                                                          : 'Top 10s',
                                                      color:
                                                          radio ? _mint : _blue,
                                                      bold: true)),
                                              if (radio && station != null)
                                                const Icon(Icons.graphic_eq,
                                                    size: 16, color: _mint)
                                              else
                                                const Icon(Icons.chevron_right,
                                                    size: 15, color: _muted),
                                              const SizedBox(width: 10)
                                            ]))),
                                  Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceEvenly,
                                      children: [
                                        tool(
                                            'Settings',
                                            Icons.settings_outlined,
                                            () => Navigator.of(context).push(
                                                MaterialPageRoute(
                                                    builder: (_) =>
                                                        const SettingsScreen()))),
                                        tool(
                                            'Full Musly interface',
                                            Icons.dashboard_outlined,
                                            widget.classic),
                                        tool(
                                            'Keyboard shortcuts',
                                            Icons.keyboard_outlined,
                                            () => showDialog<void>(
                                                context: context,
                                                builder: (ctx) => AlertDialog(
                                                        title: const Text(
                                                            'Keyboard shortcuts'),
                                                        content: const Text(
                                                            'J or Ctrl+F     Search\n↑ / ↓                Select track\nEnter             Play selection\nQ                    Add to queue\nSpace           Play / pause\nZ / B              Previous / next\nEsc                Clear search\n\nDouble-click to play. Right-click for more.'),
                                                        actions: [
                                                          TextButton(
                                                              onPressed: () =>
                                                                  Navigator.pop(
                                                                      ctx),
                                                              child: const Text(
                                                                  'Close'))
                                                        ])))
                                      ])
                                ]))),
                    Expanded(
                        child: Column(children: [
                      Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(children: [
                            Expanded(
                                child: queue
                                    ? Align(
                                        alignment: Alignment.centerLeft,
                                        child: label(
                                            station == null
                                                ? 'Play queue   /   ${number(length)} tracks'
                                                : 'Radio   /   ${station.name}   /   ${status.$2 + 1} of $length',
                                            size: 16,
                                            bold: true))
                                    : TextField(
                                        controller: input,
                                        focusNode: focus,
                                        onChanged: (_) => filter(),
                                        onSubmitted: (_) => play(selected),
                                        style: const TextStyle(fontSize: 14),
                                        decoration: InputDecoration(
                                            filled: true,
                                            fillColor: _panel,
                                            isDense: true,
                                            hintText: compact
                                                ? 'Search tracks   ·   Ctrl+F'
                                                : 'Search title, artist, album, year or format    ·    Ctrl+F',
                                            hintStyle: const TextStyle(
                                                color: _muted, fontSize: 13),
                                            prefixIcon: const Icon(Icons.search,
                                                size: 19),
                                            suffixIcon: input.text.isEmpty
                                                ? null
                                                : tool(
                                                    'Clear search', Icons.close,
                                                    () {
                                                    input.clear();
                                                    filter();
                                                    focus.requestFocus();
                                                  }),
                                            border: OutlineInputBorder(
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                                borderSide: BorderSide.none)))),
                            const SizedBox(width: 8),
                            if (!queue)
                              TextButton.icon(
                                  onPressed: visible.isEmpty
                                      ? null
                                      : () {
                                          final songs = visible
                                              .map((t) => t.song)
                                              .toList()
                                            ..shuffle();
                                          player.playSong(songs.first,
                                              playlist: songs, startIndex: 0);
                                        },
                                  icon: const Icon(Icons.shuffle, size: 16),
                                  label: Text(compact ? 'Mix' : 'Mix results')),
                            tool(
                                'Locate playing track',
                                Icons.my_location,
                                player.currentSong == null
                                    ? null
                                    : jumpToCurrent),
                            tool('Refresh library', Icons.refresh,
                                loading ? null : refresh),
                          ])),
                      if (artist != null || album != null)
                        Row(children: [
                          const SizedBox(width: 14),
                          Expanded(
                              child: label(artist ?? albumName ?? 'Album',
                                  color: _mint)),
                          tool('Clear filter', Icons.close, () {
                            artist = null;
                            album = null;
                            filter();
                          })
                        ]),
                      header(compact),
                      Expanded(
                          child: length == 0
                              ? Center(
                                  child: loading && !queue
                                      ? const CircularProgressIndicator()
                                      : label(
                                          queue
                                              ? 'Queue empty  ·  Select a track and press Q'
                                              : failed
                                                  ? 'Could not load library. Click refresh.'
                                                  : 'No matching tracks',
                                          color: _muted))
                              : Scrollbar(
                                  controller: scroll,
                                  thumbVisibility: true,
                                  interactive: true,
                                  child: ListView.builder(
                                      controller: scroll,
                                      itemExtent: 34,
                                      itemCount: length,
                                      itemBuilder: (_, i) {
                                        final s = at(i);
                                        final playing = queue
                                            ? i == status.$2
                                            : s.id == status.$1;
                                        return Material(
                                            color: i == selected
                                                ? const Color(0xff283d51)
                                                : playing
                                                    ? const Color(0xff1a342f)
                                                    : i.isOdd
                                                        ? const Color(
                                                            0xff151a22)
                                                        : _bg,
                                            child: InkWell(
                                                onTap: () {
                                                  keys.requestFocus();
                                                  move(i);
                                                },
                                                onDoubleTap: () => play(i),
                                                onSecondaryTapDown: (d) {
                                                  move(i);
                                                  menu(i, d.globalPosition);
                                                },
                                                child: Row(children: [
                                                  SizedBox(
                                                      width: 52,
                                                      child: Center(
                                                          child: playing
                                                              ? const Icon(
                                                                  Icons
                                                                      .equalizer,
                                                                  color: _mint,
                                                                  size: 17)
                                                              : Text('${i + 1}',
                                                                  style: _mono
                                                                      .copyWith(
                                                                          fontSize:
                                                                              11)))),
                                                  Expanded(
                                                      flex: 38,
                                                      child: label(s.title,
                                                          color: playing
                                                              ? _mint
                                                              : _ink,
                                                          bold: playing)),
                                                  cell(s.artist, 26),
                                                  cell(s.album, 26),
                                                  if (!compact)
                                                    SizedBox(
                                                        width: 52,
                                                        child: Text(
                                                            '${s.year ?? ""}',
                                                            style: _mono)),
                                                  SizedBox(
                                                      width: 55,
                                                      child: Text(
                                                          s.formattedDuration,
                                                          style: _mono)),
                                                  SizedBox(
                                                      width: 40,
                                                      child: queue
                                                          ? tool(
                                                              'Remove',
                                                              Icons.close,
                                                              () => player
                                                                  .removeFromQueue(
                                                                      i),
                                                              size: 16)
                                                          : tool(
                                                              'Add to queue · Q',
                                                              Icons.add,
                                                              () => enqueue(
                                                                  s, false),
                                                              size: 16)),
                                                  const SizedBox(width: 8)
                                                ])));
                                      }))),
                      Container(
                          height: 30,
                          color: _panel,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(children: [
                            Expanded(
                                child: ValueListenableBuilder<int>(
                                    valueListenable: count,
                                    builder: (_, n, child) => label(
                                        loading
                                            ? 'Indexing  ·  ${number(n)} tracks'
                                            : failed
                                                ? 'Refresh failed  ·  Retry with ↻'
                                                : '${number(length)} tracks   /   ${number(catalog?.rows.length ?? 0)} in library',
                                        color: failed
                                            ? Colors.orangeAccent
                                            : _muted,
                                        size: 12))),
                            label(
                                compact
                                    ? 'Enter  Play    Q  Queue'
                                    : 'Enter  Play     Q  Queue     Space  Pause     Right-click  More',
                                size: 11,
                                color: _muted)
                          ]))
                    ]))
                  ]))
                ]))));
  }

  Widget cell(String? s, int flex) => Expanded(
      flex: flex,
      child: Padding(
          padding: const EdgeInsets.only(left: 8, right: 6),
          child: label(s ?? '—', color: _muted)));
  Widget header(bool compact) {
    Widget head(ColumnKey k, String name) => InkWell(
        onTap: queue
            ? null
            : () {
                reverse = sort == k ? !reverse : false;
                sort = k;
                filter();
              },
        child: Align(
            alignment: Alignment.centerLeft,
            child: label(
                '$name${!queue && sort == k ? (reverse ? " ↓" : " ↑") : ""}',
                size: 11,
                bold: true,
                color: sort == k ? _mint : _muted)));
    return Container(
        height: 29,
        color: const Color(0xff202733),
        child: Row(children: [
          SizedBox(
              width: 52,
              child: Center(child: label('#', color: _muted, size: 11))),
          Expanded(flex: 38, child: head(ColumnKey.title, 'TITLE')),
          Expanded(
              flex: 26,
              child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: head(ColumnKey.artist, 'ARTIST'))),
          Expanded(
              flex: 26,
              child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: head(ColumnKey.album, 'ALBUM'))),
          if (!compact)
            SizedBox(width: 52, child: head(ColumnKey.year, 'YEAR')),
          SizedBox(width: 55, child: head(ColumnKey.duration, 'TIME')),
          const SizedBox(width: 48)
        ]));
  }
}

class _Deck extends StatefulWidget {
  final VoidCallback onToggle, locate, video;
  const _Deck(
      {required this.onToggle, required this.locate, required this.video});
  @override
  State<_Deck> createState() => _DeckState();
}

class _DeckState extends State<_Deck> {
  double restoreVolume = 0.5;
  VoidCallback get locate => widget.locate;
  VoidCallback get video => widget.video;
  VoidCallback get onToggle => widget.onToggle;
  @override
  Widget build(BuildContext context) {
    final p = context.read<PlayerProvider>();
    final state = context.select<
            PlayerProvider, (Song?, bool, bool, bool, RepeatMode, int, int, int)>(
        (v) => (
              v.currentSong,
              v.isPlaying,
              v.isLoading,
              v.shuffleEnabled,
              v.repeatMode,
              v.position.inSeconds,
              v.duration.inSeconds,
              (v.volume * 100).round()
            ));
    final s = state.$1;
    final len = state.$7 > 0 ? state.$7 : (s?.duration ?? 0);
    final wide = MediaQuery.sizeOf(context).width >= 960;
    return Container(
        color: const Color(0xff1e2531),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Row(children: [
          SizedBox(
              width: wide ? 155 : 129,
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.graphic_eq, color: _mint, size: 23),
                      const SizedBox(width: 5),
                      Flexible(
                          child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: label('KeenAmp', size: 18, bold: true)))
                    ]),
                    const SizedBox(height: 9),
                    Text('NAVIDROME',
                        style: _mono.copyWith(
                            fontSize: 11, letterSpacing: 2.1, color: _blue)),
                  ])),
          Expanded(
              child: Material(
                  color: const Color(0xff090e14),
                  borderRadius: BorderRadius.circular(7),
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 9, 12, 4),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Row(children: [
                          SizedBox(
                              width: wide ? 104 : 85,
                              child: Text(clock(state.$6),
                                  maxLines: 1,
                                  style: _mono.copyWith(
                                      color: _mint,
                                      fontSize: wide ? 30 : 24,
                                      fontWeight: FontWeight.w700))),
                          Expanded(
                              child: InkWell(
                                  onTap: s == null ? null : locate,
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        label(s?.title ?? 'Ready to play',
                                            bold: true, size: 15, color: _mint),
                                        label(
                                            s == null
                                                ? 'Double-click a track to start'
                                                : [s.artist, s.album]
                                                    .whereType<String>()
                                                    .join('  /  '),
                                            color: _muted,
                                            size: 12)
                                      ]))),
                          if (wide && s != null)
                            Padding(
                                padding: const EdgeInsets.only(left: 8),
                                child: Column(children: [
                                  Text((s.suffix ?? '').toUpperCase(),
                                      style: _mono.copyWith(color: _blue)),
                                  Text(
                                      s.bitRate == null
                                          ? ''
                                          : '${s.bitRate} kbps',
                                      style: _mono.copyWith(fontSize: 11))
                                ])),
                          tool(
                              'Find music video on YouTube',
                              Icons.smart_display_outlined,
                              s == null ? null : video)
                        ]),
                        Row(children: [
                          Expanded(
                              child: _Fader(
                                  value: len == 0
                                      ? 0
                                      : (state.$6 / len).clamp(0.0, 1.0),
                                  update: p.seekToProgress)),
                          const SizedBox(width: 8),
                          Text(clock(len), style: _mono)
                        ])
                      ])))),
          const SizedBox(width: 10),
          SizedBox(
              width: wide ? 306 : 258,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      tool('Previous · Z', Icons.skip_previous_rounded,
                          p.skipPrevious,
                          size: 24),
                      IconButton.filled(
                          style: IconButton.styleFrom(
                              backgroundColor: _mint, foregroundColor: _bg),
                          tooltip: 'Play / pause · Space',
                          onPressed: onToggle,
                          icon: Icon(
                              state.$2
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 26)),
                      tool('Stop', Icons.stop_rounded, p.stop, size: 21),
                      tool('Next · B', Icons.skip_next_rounded, p.skipNext,
                          size: 24),
                      tool('Shuffle', Icons.shuffle, () => p.toggleShuffle(),
                          on: state.$4),
                      tool(
                          'Repeat · ${state.$5.name}',
                          state.$5 == RepeatMode.one
                              ? Icons.repeat_one
                              : Icons.repeat,
                          p.toggleRepeat,
                          on: state.$5 != RepeatMode.off)
                    ]),
                Row(children: [
                  tool('Mute / restore',
                      state.$8 == 0 ? Icons.volume_off : Icons.volume_up, () {
                    if (p.volume > 0) {
                      restoreVolume = p.volume;
                      p.setVolume(0);
                    } else {
                      p.setVolume(restoreVolume);
                    }
                  }),
                  Expanded(
                      child: _Fader(
                          value: p.volume, update: p.setVolume, live: true)),
                  SizedBox(
                      width: 45,
                      child: Text('${state.$8}%',
                          textAlign: TextAlign.center, style: _mono))
                ])
              ]))
        ]));
  }
}

class _Fader extends StatefulWidget {
  final double value;
  final ValueChanged<double> update;
  final bool live;
  const _Fader({required this.value, required this.update, this.live = false});
  @override
  State<_Fader> createState() => _FaderState();
}

class _FaderState extends State<_Fader> {
  double? drag;
  @override
  Widget build(BuildContext context) => SizedBox(
      height: 23,
      child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 7)),
          child: Slider(
              value: drag ?? widget.value.clamp(0.0, 1.0),
              activeColor: _mint,
              inactiveColor: _edge,
              onChanged: (v) {
                setState(() => drag = v);
                if (widget.live) widget.update(v);
              },
              onChangeEnd: (v) {
                widget.update(v);
                setState(() => drag = null);
              })));
}

class _Charts extends StatefulWidget {
  final ChartArchive archive;
  final ValueChanged<Uri> open;
  final ValueChanged<List<Song>> play;
  final ValueChanged<Song> single;
  const _Charts(this.archive, this.open, this.play, this.single);
  @override
  State<_Charts> createState() => _ChartsState();
}

class _ChartsState extends State<_Charts> {
  late ChartWeek week;
  List<ChartWeek> get weeks => widget.archive.weeks;
  @override
  void initState() {
    super.initState();
    final favourites =
        weeks.where((w) => w.country == 'UK' && w.year == '1991');
    week = (favourites.isEmpty ? weeks : favourites)
        .reduce((a, b) => a.countdown.length >= b.countdown.length ? a : b);
  }

  Widget select(String value, List<String> choices, ValueChanged<String> action,
          {String Function(String)? title, bool expand = false}) =>
      DropdownButton<String>(
          value: value,
          menuMaxHeight: 340,
          isExpanded: expand,
          menuWidth: expand ? 320 : null,
          underline: const SizedBox.shrink(),
          items: [
            for (final s in choices)
              DropdownMenuItem(value: s, child: label(title?.call(s) ?? s))
          ],
          onChanged: (v) {
            if (v != null) setState(() => action(v));
          });
  @override
  Widget build(BuildContext context) {
    final season = weeks
        .where((w) => w.country == week.country && w.year == week.year)
        .toList();
    final tracks = week.countdown;
    return Dialog(
        backgroundColor: _panel,
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 690, maxHeight: 640),
            child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(children: [
                  Row(children: [
                    const Icon(Icons.live_tv, color: _mint),
                    const SizedBox(width: 10),
                    label('VIDEO//20', color: _mint, bold: true, size: 18),
                    const SizedBox(width: 14),
                    label('Weekly Top 10', size: 16, bold: true),
                    const Spacer(),
                    tool('Close', Icons.close, () => Navigator.pop(context))
                  ]),
                  Row(children: [
                    select(
                        week.country,
                        weeks.map((e) => e.country).toSet().toList(),
                        (v) => week = weeks.firstWhere(
                            (w) =>
                                w.country == v &&
                                w.year == week.year &&
                                w.date.compareTo(week.date) >= 0,
                            orElse: () => weeks.lastWhere(
                                (w) => w.country == v && w.year == week.year)),
                        title: (v) => v == 'AU' ? 'Australia' : 'UK'),
                    const SizedBox(width: 16),
                    select(
                        week.year,
                        weeks
                            .where((w) => w.country == week.country)
                            .map((w) => w.year)
                            .toSet()
                            .toList(),
                        (v) => week = weeks.firstWhere(
                            (w) => w.country == week.country && w.year == v)),
                    const SizedBox(width: 8),
                    tool(
                        'Previous week',
                        Icons.chevron_left,
                        season.first == week
                            ? null
                            : () => setState(
                                () => week = season[season.indexOf(week) - 1])),
                    Expanded(
                        child: select(
                            week.date,
                            season.map((w) => w.date).toList(),
                            (v) => week = season.firstWhere((w) => w.date == v),
                            title: (v) =>
                                season.firstWhere((w) => w.date == v).menuLabel,
                            expand: true)),
                    tool(
                        'Next week',
                        Icons.chevron_right,
                        season.last == week
                            ? null
                            : () => setState(
                                () => week = season[season.indexOf(week) + 1])),
                    const SizedBox(width: 8),
                    TextButton.icon(
                        onPressed: () {
                          final pool = weeks
                              .where((w) =>
                                  w.tracks
                                      .where((t) => t.song != null)
                                      .length >=
                                  6)
                              .toList();
                          setState(() => week =
                              ((pool.isEmpty ? weeks.toList() : pool)
                                    ..shuffle())
                                  .first);
                        },
                        icon: const Icon(Icons.casino_outlined, size: 17),
                        label: const Text('Surprise me'))
                  ]),
                  const Divider(height: 1, color: _edge),
                  Expanded(
                      child: ListView.builder(
                          itemExtent: 39,
                          itemCount: week.tracks.length,
                          itemBuilder: (_, i) {
                            final t = week.tracks[i];
                            return Row(children: [
                              SizedBox(
                                  width: 37,
                                  child: Text('#${t.rank}',
                                      style: _mono.copyWith(color: _mint))),
                              Expanded(
                                  flex: 5, child: label(t.title, bold: true)),
                              Expanded(
                                  flex: 4,
                                  child: label(t.artist, color: _muted)),
                              if (t.song == null)
                                label('No match', size: 11, color: _muted)
                              else
                                tool(
                                    'Play from Navidrome',
                                    Icons.play_arrow_rounded,
                                    () => widget.single(t.song!),
                                    on: true),
                              tool(
                                  'Open video on YouTube',
                                  Icons.smart_display_outlined,
                                  () => widget.open(t.video))
                            ]);
                          })),
                  const Divider(height: 1, color: _edge),
                  Row(children: [
                    Expanded(
                        child: label(
                            '${tracks.length} of 10 matched in your library',
                            color: _muted)),
                    TextButton(
                        onPressed: tracks.isEmpty
                            ? null
                            : () {
                                context
                                    .read<PlayerProvider>()
                                    .addAllToQueue(tracks);
                                Navigator.pop(context);
                              },
                        child: const Text('Add to queue')),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: _mint, foregroundColor: _bg),
                        onPressed: tracks.isEmpty
                            ? null
                            : () {
                                Navigator.pop(context);
                                widget.play(tracks);
                              },
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Play 10 → 1'))
                  ])
                ]))));
  }
}
