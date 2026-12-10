import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'profile_data.dart';
import 'profile_widgets.dart';

String profileNumber(BuildContext context, Object? value) => value is num
    ? MaterialLocalizations.of(context).formatDecimal(value.round())
    : 'Unavailable';

String profileDate(BuildContext context, String value) =>
    MaterialLocalizations.of(context).formatMediumDate(profileUtcDate(value));

String profileDistance(BuildContext context, Object? value, String units) {
  if (value is! num) return 'Unavailable';
  if (units == 'km' && value < 1000) {
    return '${profileNumber(context, value)} m';
  }
  return '${(value / (units == 'mi' ? 1609.344 : 1000)).toStringAsFixed(2)} $units';
}

String profileArea(BuildContext context, Object? value, String units) {
  if (value is! num) return 'Unavailable';
  if (units == 'km' && value < 10000) {
    return '${profileNumber(context, value)} m²';
  }
  return units == 'mi'
      ? value < 25899.881
            ? '${profileNumber(context, value * 10.7639104)} ft²'
            : '${(value / 2589988.110336).toStringAsFixed(2)} mi²'
      : '${(value / 1000000).toStringAsFixed(2)} km²';
}

String profileDuration(Object? value) {
  if (value is! num) return 'Unavailable';
  final duration = Duration(milliseconds: value.toInt());
  if (duration.inMinutes == 0) return '${duration.inSeconds} s';
  if (duration.inHours == 0) return '${duration.inMinutes} min';
  return '${duration.inHours} h ${duration.inMinutes.remainder(60)} min';
}

String _dayKey(DateTime day) => day.toIso8601String().substring(0, 10);

class ProfileHeatmap extends StatefulWidget {
  const ProfileHeatmap({super.key, required this.data});
  final ProfileData data;

  @override
  State<ProfileHeatmap> createState() => _ProfileHeatmapState();
}

class _ProfileHeatmapState extends State<ProfileHeatmap> {
  DateTime? _selected;
  DateTime? _hovered;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final days = calendarDays(data.today);
    final weeks = (days.length / 7).ceil();
    final selected = _hovered ?? _selected ?? data.today;
    final entry = data.calendar[_dayKey(selected)];
    final units = data.identity['distance_units'] as String;
    final theme = Theme.of(context);
    final palette = [
      theme.colorScheme.surfaceContainerHighest,
      ...(theme.brightness == Brightness.dark
          ? const [
              Color(0xff245540),
              Color(0xff337957),
              Color(0xff63ad77),
              Color(0xffa3d995),
            ]
          : const [
              Color(0xffbddbb5),
              Color(0xff79b77d),
              Color(0xff468e57),
              Color(0xff235847),
            ]),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Last 12 weeks · UTC', style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, box) {
            const labelWidth = 33.0;
            final weekWidth = math.min(
              43.0,
              (box.maxWidth - labelWidth) / weeks,
            );
            final height = math.min(32.0, weekWidth);
            return SizedBox(
              width: labelWidth + weeks * weekWidth,
              child: Column(
                children: [
                  SizedBox(
                    height: 20,
                    child: Stack(
                      children: [
                        for (var week = 0; week < weeks; week++)
                          if (_month(days, week) case final month?)
                            Positioned(
                              left: labelWidth + week * weekWidth,
                              right: 0,
                              child: Text(
                                _monthLabel(context, month),
                                maxLines: 1,
                                overflow: TextOverflow.clip,
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                      ],
                    ),
                  ),
                  for (var weekday = 0; weekday < 7; weekday++)
                    Row(
                      children: [
                        SizedBox(
                          width: labelWidth,
                          child: Text(
                            const [
                              'Mon',
                              '',
                              'Wed',
                              '',
                              'Fri',
                              '',
                              'Sun',
                            ][weekday],
                            style: theme.textTheme.labelSmall,
                            maxLines: 1,
                          ),
                        ),
                        for (var week = 0; week < weeks; week++)
                          SizedBox(
                            width: weekWidth,
                            height: height,
                            child: week * 7 + weekday >= days.length
                                ? null
                                : _dayTile(
                                    context,
                                    days[week * 7 + weekday],
                                    selected,
                                    palette,
                                    units,
                                  ),
                          ),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 5,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('No distance', style: theme.textTheme.labelSmall),
            for (final color in palette)
              Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            Text('More distance', style: theme.textTheme.labelSmall),
          ],
        ),
        Row(
          children: [
            IconButton(
              tooltip: 'Previous day',
              onPressed: selected.isAfter(days.whereType<DateTime>().first)
                  ? () => setState(() {
                      _hovered = null;
                      _selected = selected.subtract(const Duration(days: 1));
                    })
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                profileDate(context, _dayKey(selected)),
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              tooltip: 'Next day',
              onPressed: selected.isBefore(data.today)
                  ? () => setState(() {
                      _hovered = null;
                      _selected = selected.add(const Duration(days: 1));
                    })
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        ProfileMetric(
          'Distance',
          profileDistance(
            context,
            entry == null ? 0 : entry['distance'],
            units,
          ),
        ),
        ProfileMetric(
          'Completed sessions',
          profileNumber(context, entry == null ? 0 : entry['sessions']),
        ),
        ProfileMetric(
          'Walking time',
          profileDuration(entry == null ? 0 : entry['duration_ms']),
        ),
        ProfileMetric(
          'New cells',
          profileNumber(context, entry == null ? 0 : entry['new_cells']),
        ),
      ],
    );
  }

  DateTime? _month(List<DateTime?> days, int week) {
    final dates = days.skip(week * 7).take(7).whereType<DateTime>();
    if (week == 0) return dates.first;
    final start = dates.where((day) => day.day == 1).firstOrNull;
    // Adjacent month labels would overlap on a narrow screen.
    if (week == 1 || week == (days.length - 1) ~/ 7) return null;
    return start;
  }

  String _monthLabel(BuildContext context, DateTime date) {
    final label = MaterialLocalizations.of(
      context,
    ).formatMonthYear(date).replaceAll(RegExp(r'[\d\s/.-]+'), '');
    return label.isEmpty
        ? '${date.month}'
        : label.characters.take(3).toString();
  }

  Widget _dayTile(
    BuildContext context,
    DateTime? day,
    DateTime selected,
    List<Color> palette,
    String units,
  ) {
    if (day == null) return const SizedBox.shrink();
    final meters = widget.data.calendar[_dayKey(day)]?['distance'] as num? ?? 0;
    final label =
        '${profileDate(context, _dayKey(day))}, ${profileDistance(context, meters, units)}';
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      selected: day == selected,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = day),
        onExit: (_) {
          if (_hovered == day) setState(() => _hovered = null);
        },
        child: InkWell(
          onTap: () => setState(() => _selected = day),
          onFocusChange: (focused) {
            if (focused) setState(() => _selected = day);
          },
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette[heatIntensity(meters)],
                border: day == selected
                    ? Border.all(color: colors.onSurface, width: 2)
                    : null,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ExpeditionTile extends StatelessWidget {
  const ExpeditionTile({
    super.key,
    required this.activity,
    required this.units,
  });
  final Json activity;
  final String units;

  @override
  Widget build(BuildContext context) {
    final date = profileDate(context, activity['ended_at'] as String);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.directions_walk),
      title: Text(profileDistance(context, activity['distance'], units)),
      subtitle: Text(
        '$date · ${profileDuration(activity['active_ms'])} · ${profileNumber(context, activity['new_cells'])} cells\n'
        '${profileArea(context, activity['new_area'], units)} explored · Validated',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showDialog<void>(
        context: context,
        useRootNavigator: false,
        builder: (context) => AlertDialog(
          title: Text(date),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ProfileMetric(
                  'Distance',
                  profileDistance(context, activity['distance'], units),
                ),
                ProfileMetric(
                  'Walking time',
                  profileDuration(activity['active_ms']),
                ),
                ProfileMetric(
                  'New cells',
                  profileNumber(context, activity['new_cells']),
                ),
                ProfileMetric(
                  'New area',
                  profileArea(context, activity['new_area'], units),
                ),
                const ProfileMetric('Validation', 'Accepted'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }
}

class ProfileHistory extends StatefulWidget {
  const ProfileHistory({super.key, required this.api, required this.units});
  final ProfileApi api;
  final String units;

  @override
  State<ProfileHistory> createState() => _ProfileHistoryState();
}

class _ProfileHistoryState extends State<ProfileHistory> {
  final _activities = <Json>[];
  bool _loading = false;
  bool _failed = false;
  bool _more = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final result = await widget.api.history(_activities.lastOrNull);
      if (!mounted) return;
      setState(() {
        _more = result.length > ProfileApi.pageSize;
        _activities.addAll(result.take(ProfileApi.pageSize));
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Activity history')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740),
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: _activities.length + 1,
          itemBuilder: (context, index) {
            if (index < _activities.length) {
              return ExpeditionTile(
                activity: _activities[index],
                units: widget.units,
              );
            }
            if (_loading) {
              return const LinearProgressIndicator(
                semanticsLabel: 'Loading expeditions',
              );
            }
            if (_failed) {
              return Column(
                children: [
                  const Text('Could not load expeditions.'),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ],
              );
            }
            if (_activities.isEmpty) {
              return const Text('No validated expeditions yet.');
            }
            if (!_more) return const SizedBox.shrink();
            return OutlinedButton(
              onPressed: _load,
              child: const Text('Load more'),
            );
          },
        ),
      ),
    ),
  );
}
