import 'package:flutter/material.dart';
import '../../models/song.dart';
import '../../services/keen_charts.dart';
import '../../services/keen_radio.dart';

class RadioDialog extends StatefulWidget {
  final ChartArchive archive;
  final ChartStation? current;
  final Song? previous;
  const RadioDialog(this.archive, this.current, this.previous, {super.key});
  @override
  State<RadioDialog> createState() => _RadioDialogState();
}

class _RadioDialogState extends State<RadioDialog> {
  late String region, period;
  late ChartStation station;
  late List<Song> lineup;
  static const mint = Color(0xff96f5b6);
  static const muted = Color(0xffa2aec0);

  @override
  void initState() {
    super.initState();
    region = widget.current?.region ?? 'UK + AU';
    period = widget.current?.period ?? 'All years';
    tune();
  }

  void tune() {
    station = ChartStation(widget.archive, region, period);
    lineup = station.rotation(previous: widget.previous);
  }

  Widget picker(String title, String value, List<String> options,
          ValueChanged<String> change) =>
      Expanded(
          child: DropdownButtonFormField<String>(
              key: ValueKey(value),
              initialValue: value,
              isExpanded: true,
              menuMaxHeight: 300,
              decoration: InputDecoration(
                  labelText: title,
                  border: const OutlineInputBorder(),
                  isDense: true),
              items: [
                for (final option in options)
                  DropdownMenuItem(
                      value: option,
                      child: Text(option, overflow: TextOverflow.ellipsis))
              ],
              onChanged: (v) {
                if (v != null) {
                  setState(() {
                    change(v);
                    tune();
                  });
                }
              }));
  @override
  Widget build(BuildContext context) {
    final years = widget.archive.weeks.map((w) => w.year).toSet().toList()
      ..sort();
    final decades = years.map((y) => '${y.substring(0, 3)}0s').toSet();
    final duration =
        lineup.fold<int>(0, (sum, s) => sum + (s.duration ?? 0)) ~/ 60;
    final ready = lineup.length >= 2;
    return Dialog(
        backgroundColor: const Color(0xff191f29),
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600, maxHeight: 570),
            child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(children: [
                  Row(children: [
                    const Icon(Icons.radio, color: mint),
                    const SizedBox(width: 10),
                    const Expanded(
                        child: Text('KeenAmp Radio',
                            style: TextStyle(
                                fontSize: 21,
                                color: mint,
                                fontWeight: FontWeight.bold))),
                    const Text('VIDEO//20',
                        style: TextStyle(color: muted, fontFamily: 'Consolas')),
                    IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close))
                  ]),
                  const SizedBox(height: 16),
                  Row(children: [
                    picker(
                        'Chart',
                        region,
                        [
                          'UK + AU',
                          ...widget.archive.weeks.map((w) => w.country).toSet()
                        ],
                        (v) => region = v),
                    const SizedBox(width: 14),
                    picker('Period', period,
                        ['All years', ...decades, ...years], (v) => period = v)
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                        child: Text(
                            '${lineup.length} tracks  /  ${duration ~/ 60}h ${duration % 60}m',
                            style: const TextStyle(
                                color: mint, fontFamily: 'Consolas'))),
                    TextButton.icon(
                        onPressed: ready ? () => setState(tune) : null,
                        icon: const Icon(Icons.shuffle, size: 16),
                        label: const Text('New mix'))
                  ]),
                  const Divider(height: 1),
                  Expanded(
                      child: ready
                          ? ListView.builder(
                              key: ObjectKey(lineup),
                              itemCount: lineup.length,
                              itemExtent: 46,
                              itemBuilder: (_, i) {
                                final song = lineup[i],
                                    hit = station.hits[song.id]!;
                                return Row(children: [
                                  SizedBox(
                                      width: 38,
                                      child: Text('${i + 1}',
                                          style: const TextStyle(
                                              color: muted,
                                              fontFamily: 'Consolas'))),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                        Text(song.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                color: i == 0
                                                    ? mint
                                                    : Colors.white,
                                                fontWeight: FontWeight.w600)),
                                        Text(song.artist ?? '',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                color: muted, fontSize: 12))
                                      ])),
                                  const SizedBox(width: 8),
                                  Text('Peak #${hit.peak}',
                                      style: const TextStyle(
                                          color: muted, fontSize: 12))
                                ]);
                              })
                          : const Center(
                              child: Text(
                                  'Choose a wider period for at least two matches.'))),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(children: [
                    const Expanded(
                        child: Text(
                            'A fresh mix after every rotation.\nReplaces your queue and turns shuffle and repeat off.',
                            style: TextStyle(color: muted, fontSize: 12))),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: mint,
                            foregroundColor: Colors.black),
                        onPressed: ready
                            ? () => Navigator.pop(context, (station, lineup))
                            : null,
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Start radio'))
                  ])
                ]))));
  }
}
