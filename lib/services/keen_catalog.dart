import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import '../models/song.dart';
import '../models/server_config.dart';
import 'subsonic_service.dart';

enum ColumnKey { title, artist, album, year, duration }

enum Shelf { all, starred, eighties, nineties, extended, lossless, queue }

String number(int n) => n
    .toString()
    .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
Uri videoSearch(Song song) => Uri.https('www.youtube.com', '/results', {
      'search_query': [song.artist, song.title, 'official music video']
          .whereType<String>()
          .join(' ')
    });

class Track {
  final Song song;
  final String text;
  final String artist, album, title;
  Track(Song s)
      : song = s,
        artist = (s.artist ?? '').toLowerCase(),
        album = (s.album ?? '').toLowerCase(),
        title = s.title.toLowerCase(),
        text = [s.title, s.artist, s.album, s.genre, s.year, s.suffix]
            .whereType<Object>()
            .join(' ')
            .toLowerCase();
  bool matches(Shelf shelf) {
    final y = song.year ?? 0;
    switch (shelf) {
      case Shelf.all:
      case Shelf.queue:
        return true;
      case Shelf.starred:
        return song.starred == true;
      case Shelf.eighties:
        return y >= 1980 && y < 1990;
      case Shelf.nineties:
        return y >= 1990 && y < 2000;
      case Shelf.extended:
        return title.contains('extended') ||
            title.contains('remix') ||
            title.contains('12"') ||
            title.contains('12 inch');
      case Shelf.lossless:
        return ['flac', 'alac', 'wav', 'aiff', 'ape']
            .contains(song.suffix?.toLowerCase());
    }
  }
}

class KeenCatalog {
  final List<Track> rows;
  KeenCatalog(Iterable<Song> songs) : rows = songs.map(Track.new).toList();
  List<Track> find(String query, Shelf shelf, {String? artist, String? album}) {
    final words = query
        .toLowerCase()
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    return rows.where((r) {
      if (!r.matches(shelf) ||
          artist != null && artist != r.song.artist ||
          album != null && album != r.song.albumId) {
        return false;
      }
      for (final w in words) {
        if (!r.text.contains(w)) return false;
      }
      return true;
    }).toList();
  }

  static int compare(Track a, Track b, ColumnKey key) {
    int c = switch (key) {
      ColumnKey.title => a.title.compareTo(b.title),
      ColumnKey.artist => a.artist.compareTo(b.artist),
      ColumnKey.album => a.album.compareTo(b.album),
      ColumnKey.year => (a.song.year ?? 0).compareTo(b.song.year ?? 0),
      ColumnKey.duration =>
        (a.song.duration ?? 0).compareTo(b.song.duration ?? 0),
    };
    if (c == 0) c = a.album.compareTo(b.album);
    if (c == 0) c = (a.song.track ?? 0).compareTo(b.song.track ?? 0);
    return c != 0 ? c : a.title.compareTo(b.title);
  }
}

Future<List<Song>> collectTracks(Future<List<Song>> Function(int) page,
    void Function(List<Song>) progress, bool Function() cancelled) async {
  final byId = <String, Song>{};
  int offset = 0;
  while (!cancelled()) {
    final batch = await page(offset);
    if (batch.isEmpty) break;
    final before = byId.length;
    for (final s in batch) {
      if (s.id.isNotEmpty) byId[s.id] = s;
    }
    if (byId.length == before) throw StateError('Server repeated a page');
    offset += batch.length;
    progress(batch);
  }
  return byId.values.toList();
}

// Only track metadata is cached. Never persist authentication or stream URLs.
Future<File> catalogFile(ServerConfig config) async {
  final key = sha256.convert(utf8.encode(jsonEncode(
      [config.normalizedUrl, config.username, config.selectedMusicFolderIds])));
  return File(
      '${(await getApplicationSupportDirectory()).path}/catalog-$key.json');
}

Future<KeenCatalog> readCatalog(String path) async {
  final data = jsonDecode(await File(path).readAsString()) as List;
  return KeenCatalog(
      data.map((row) => Song.fromJson(row as Map<String, dynamic>)));
}

Future<void> writeCatalog((String, List<Song>) request) async {
  final temp =
      File('${request.$1}.${DateTime.now().microsecondsSinceEpoch}.tmp');
  await temp.writeAsString(jsonEncode(request.$2
      .map((s) => {
            ...s.toJson(),
            if (s.starred == true) 'starred': true,
          })
      .toList()));
  await temp.rename(request.$1);
}

class CatalogLoader {
  bool cancelled = false;
  Future<KeenCatalog> load(SubsonicService server, ServerConfig config,
      void Function(KeenCatalog) preview, ValueChanged<int> progress) async {
    File? file;
    try {
      file = await catalogFile(config);
      if (await file.exists() && !cancelled) {
        final cached = await compute(readCatalog, file.path);
        if (!cancelled && cached.rows.isNotEmpty) preview(cached);
      }
    } catch (_) {/* A missing or damaged cache can be rebuilt. */}
    int count = 0;
    final songs =
        await collectTracks((offset) => server.browseTracks(offset), (batch) {
      if (cancelled) return;
      if (count == 0) preview(KeenCatalog(batch));
      count += batch.length;
      progress(count);
    }, () => cancelled);
    if (cancelled) throw StateError('Cancelled');
    final index = await compute(KeenCatalog.new, songs);
    if (file != null && !cancelled) {
      compute(writeCatalog, (file.path, songs)).catchError((Object _) {});
    }
    return index;
  }
}
