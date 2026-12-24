import 'dart:math';
import '../models/song.dart';
import 'keen_charts.dart';

class RadioHit {
  final Song song;
  int peak = 10, appearances = 0, points = 0;
  RadioHit(this.song);
  void add(int rank) {
    peak = min(peak, rank);
    appearances++;
    points += 11 - rank;
  }
}

class ChartStation {
  final String region, period;
  final Map<String, RadioHit> hits = {};
  final Random _random;
  String get name => '$region / $period';
  ChartStation(ChartArchive archive, this.region, this.period, {Random? random})
      : _random = random ?? Random() {
    for (final week in archive.weeks) {
      if (region != 'UK + AU' && region != week.country) continue;
      if (period != 'All years' &&
          period != week.year &&
          period != '${week.year.substring(0, 3)}0s') {
        continue;
      }
      for (final entry in week.tracks) {
        final song = entry.song;
        if (song != null) {
          hits.putIfAbsent(song.id, () => RadioHit(song)).add(entry.rank);
        }
      }
    }
  }

  // Weighted sampling without replacement. A fresh cycle replaces the old queue.
  List<Song> rotation({Song? previous}) {
    final order = [
      for (final hit in hits.values)
        (hit.song, -log(1 - _random.nextDouble()) / sqrt(hit.points))
    ];
    order.sort((a, b) => a.$2.compareTo(b.$2));
    final songs = order.map((e) => e.$1).toList();
    for (var i = 0; i < songs.length; i++) {
      final last = i == 0 ? previous : songs[i - 1];
      if (last == null) continue;
      final artist = last.artist?.toLowerCase();
      var j = songs.indexWhere(
          (s) => s.id != last.id && s.artist?.toLowerCase() != artist, i);
      if (j < 0 && songs[i].id == last.id) {
        j = songs.indexWhere((s) => s.id != last.id, i);
      }
      if (j > i) {
        final tmp = songs[i];
        songs[i] = songs[j];
        songs[j] = tmp;
      }
    }
    return songs;
  }
}
