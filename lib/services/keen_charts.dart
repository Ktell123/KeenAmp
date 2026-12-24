import 'dart:convert';
import 'dart:io';
import '../models/song.dart';
import 'keen_catalog.dart';

String _clean(String s) => s
    .toLowerCase()
    .replaceAll('&', 'and')
    .replaceAll(RegExp(r"[^a-z0-9\u00c0-\u024f]"), '');
String _artist(String s) =>
    _clean(s.toLowerCase().replaceFirst(RegExp(r'^the\s+'), ''));
String _key(String a, String t) => '${_artist(a)}|${_clean(t)}';

class ChartSong {
  final int rank;
  final String artist, title, id;
  final Song? song;
  ChartSong(this.rank, this.artist, this.title, this.id, this.song);
  Uri get video => RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(id)
      ? Uri.https('www.youtube.com', '/watch', {'v': id})
      : videoSearch(Song(id: '', title: title, artist: artist));
}

class ChartWeek {
  final String country, date, id;
  final List<ChartSong> tracks;
  ChartWeek(this.country, this.date, this.id, this.tracks);
  String get year => date.substring(0, 4);
  String get displayDate => '${date.substring(8, 10)} ${const [
        "Jan",
        "Feb",
        "Mar",
        "Apr",
        "May",
        "Jun",
        "Jul",
        "Aug",
        "Sep",
        "Oct",
        "Nov",
        "Dec"
      ][int.parse(date.substring(5, 7)) - 1]} $year';
  String get menuLabel => '$displayDate   (${countdown.length}/10)';
  List<Song> get countdown =>
      tracks.reversed.map((t) => t.song).whereType<Song>().toList();
}

class ChartArchive {
  final List<ChartWeek> weeks;
  final Map<String, Uri> links;
  ChartArchive(this.weeks, this.links);
  Uri? link(Song s) => links[_key(s.artist ?? '', s.title)];
}

ChartArchive matchCharts((List<dynamic>, KeenCatalog) data) {
  final lookup = <String, Song>{};
  final links = <String, Uri>{};
  for (final row in data.$2.rows) {
    final s = row.song;
    if (s.artist == null ||
        _artist(s.artist!).isEmpty ||
        _clean(s.title).isEmpty) {
      continue;
    }
    final key = _key(s.artist!, s.title);
    final old = lookup[key];
    if (old == null || (old.suffix != 'flac' && s.suffix == 'flac')) {
      lookup[key] = s;
    }
  }
  final weeks = <ChartWeek>[];
  for (final entry in data.$1) {
    final ts = <ChartSong>[];
    for (final t in entry[3]) {
      final key = _key(t[1], t[2]);
      final track = ChartSong(t[0], t[1], t[2], t[3] ?? '', lookup[key]);
      if (track.id.isNotEmpty) links.putIfAbsent(key, () => track.video);
      ts.add(track);
    }
    weeks.add(ChartWeek(entry[0], entry[1], entry[2], ts));
  }
  return ChartArchive(weeks, links);
}

Future<ChartArchive> readCharts((String, KeenCatalog) args) async {
  final raw = await File(args.$1).readAsBytes();
  final data = jsonDecode(utf8.decode(gzip.decode(raw))) as List;
  return matchCharts((data, args.$2));
}
