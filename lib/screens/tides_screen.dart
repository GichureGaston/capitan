import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../app_bloc.dart';
import '../models/marine_data.dart';
import '../models/sea_location.dart';
import '../models/weather_data.dart';
import '../services/notification_service.dart';
import '../services/tide_service.dart';
import '../utils/geo.dart';
import '../widgets/condition_tile.dart';
import '../widgets/tide_chart.dart';
import '../widgets/wind_compass.dart';

class TidesScreen extends StatelessWidget {
  const TidesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppBloc>().state;
    final location = state.location;
    final weather = state.weather;
    final marine = state.marine;

    if (location == null) {
      return _promptLocation(context);
    }
    if (weather == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (marine == null) {
      return _noMarineData(context);
    }

    return _TidesBody(location: location, weather: weather, marine: marine);
  }

  Widget _promptLocation(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.waves,
              size: 64,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            const Text('Pick a coastal location to see tides.'),
          ],
        ),
      ),
    );
  }

  Widget _noMarineData(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.waves, size: 64, color: scheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text(
              'No tide data at this location',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'The tide model covers open ocean and coastal waters. '
              'Try a spot closer to the sea.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _TidesBody extends StatefulWidget {
  const _TidesBody({
    required this.location,
    required this.weather,
    required this.marine,
  });

  final SeaLocation location;
  final WeatherData weather;
  final MarineData marine;

  @override
  State<_TidesBody> createState() => _TidesBodyState();
}

class _TidesBodyState extends State<_TidesBody> {
  late DateTime _selectedDay;
  bool _showWeekOverview = false;

  @override
  void initState() {
    super.initState();
    _selectedDay = _dateOnly(widget.weather.current.time);
  }

  @override
  void didUpdateWidget(covariant _TidesBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Keep the selected day if it's still in range; otherwise reset to today.
    final days = _availableDays();
    final selected = _selectedDay;
    final stillAvailable = days.any((d) => _isSameDay(d, selected));
    if (!stillAvailable) {
      _selectedDay = _dateOnly(widget.weather.current.time);
    }
  }

  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<DateTime> _availableDays() {
    final now = _dateOnly(widget.weather.current.time);
    final days = <DateTime>[];
    for (var i = 0; i < 7; i++) {
      days.add(now.add(Duration(days: i)));
    }
    return days;
  }

  List<TideEvent> _tidesForDay(List<TideEvent> allTides, DateTime day) {
    return allTides.where((t) => _isSameDay(t.time, day)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.weather.current.time;
    final hourly = widget.marine.hourly;

    final tides = TideService.detectTides(hourly);
    final upcoming = TideService.upcomingTides(tides, now);
    final next = upcoming.isEmpty ? null : upcoming.first;
    final levelNow = hourly.seaLevelAt(now);
    final trend = TideService.tideTrend(hourly, now);
    final range = TideService.rangeAround(hourly, now, 24);
    final uvNow = widget.weather.uvNow;

    final days = _availableDays();
    final selectedDay = _selectedDay;
    final dayTides = _tidesForDay(tides, selectedDay);
    final isToday = _isSameDay(selectedDay, _dateOnly(now));

    final DateTime chartFrom;
    final int chartWindow;
    final DateTime chartFocus;
    if (_showWeekOverview) {
      // Show a bit of yesterday for context, plus the next 7 days.
      chartFrom = now.subtract(const Duration(hours: 24));
      chartWindow = 24 + 168;
      chartFocus = now;
    } else if (isToday) {
      // Include previous tides from earlier in the day/yesterday.
      chartFrom = _dateOnly(now).subtract(const Duration(hours: 12));
      chartWindow = 48;
      chartFocus = now;
    } else {
      // Show the day with context from the previous day.
      chartFrom = DateTime(
        selectedDay.year,
        selectedDay.month,
        selectedDay.day,
      ).subtract(const Duration(hours: 12));
      chartWindow = 48;
      chartFocus = DateTime(
        selectedDay.year,
        selectedDay.month,
        selectedDay.day,
        6,
      );
    }

    final tideRows = <Widget>[];
    for (final tide in dayTides) {
      tideRows.add(
        _TideRow(
          tide: tide,
          isNext: tide == next,
          locationName: widget.location.name,
        ),
      );
    }
    if (tideRows.isEmpty) {
      tideRows.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Text(
            'No tide turning points found for this day.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _NextTideBanner(
          next: next,
          levelNow: levelNow,
          trend: trend,
          locationLabel: widget.location.name,
        ),
        const SectionHeader('Plan by day', icon: Icons.calendar_today),
        _DaySelector(
          days: days,
          selected: selectedDay,
          onSelected: (day) {
            setState(() {
              _selectedDay = day;
              _showWeekOverview = false;
            });
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _formatSelectedDayLabel(selectedDay, now),
                  style: Theme.of(context).textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                onPressed: () =>
                    setState(() => _showWeekOverview = !_showWeekOverview),
                icon: Icon(
                  _showWeekOverview ? Icons.view_day : Icons.date_range,
                  size: 18,
                ),
                label: Text(_showWeekOverview ? 'Day view' : '7-day view'),
              ),
            ],
          ),
        ),
        Card(
          elevation: 0,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 6, 10, 6),
            child: Column(
              children: [
                TideChart(
                  hourly: hourly,
                  from: chartFrom,
                  windowHours: chartWindow,
                  focusAt: chartFocus,
                ),
                const SizedBox(height: 6),
              ],
            ),
          ),
        ),
        if (range != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Expanded(
                  child: ConditionTile(
                    icon: Icons.swap_vert,
                    label: 'Tidal range · next 24 h',
                    value: '${(range.max - range.min).toStringAsFixed(2)} m',
                    sublabel:
                        'Low ${range.min.toStringAsFixed(2)} m · '
                        'high ${range.max.toStringAsFixed(2)} m',
                  ),
                ),
              ],
            ),
          ),
        SectionHeader(
          isToday
              ? 'Today\'s tides'
              : 'Tides for ${DateFormat('EEE, MMM d').format(selectedDay)}',
          icon: Icons.update,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Text(
            'Tap the bell to get a reminder 30 minutes before a tide.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        ...tideRows,
        const SectionHeader('Waves & currents', icon: Icons.waves),
        _WaveCard(marine: widget.marine),
        const SectionHeader('Wind & gusts', icon: Icons.air),
        _WindHourlyChart(weather: widget.weather),
        if (uvNow != null) ...[
          const SectionHeader('Sun while you swim', icon: Icons.wb_sunny),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'UV index is ${uvNow.toStringAsFixed(1)} right now — see the '
              'dashboard for your sunscreen plan.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Tide heights are modelled above mean sea level (Open-Meteo, '
            'Copernicus Marine). Coastal features can shift local tides — '
            'always check local tide tables for navigation-critical use.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  static String _formatSelectedDayLabel(DateTime day, DateTime now) {
    final dayFmt = DateFormat('EEEE, MMMM d');
    if (_isSameDay(day, _dateOnly(now))) {
      return 'Today · ${dayFmt.format(day)}';
    }
    final tomorrow = _dateOnly(now).add(const Duration(days: 1));
    if (_isSameDay(day, tomorrow)) {
      return 'Tomorrow · ${dayFmt.format(day)}';
    }
    return dayFmt.format(day);
  }
}

class _DaySelector extends StatelessWidget {
  const _DaySelector({
    required this.days,
    required this.selected,
    required this.onSelected,
  });

  final List<DateTime> days;
  final DateTime selected;
  final ValueChanged<DateTime> onSelected;

  static final _weekdayFormat = DateFormat('EEE');
  static final _dayFormat = DateFormat('d');
  static final _monthFormat = DateFormat('MMM');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: days.length,
        separatorBuilder: (context, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final day = days[index];
          final isSelected =
              day.year == selected.year &&
              day.month == selected.month &&
              day.day == selected.day;
          final isToday = _isToday(day);

          return InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => onSelected(day),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 62,
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? scheme.primaryContainer
                    : scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected ? scheme.primary : scheme.outlineVariant,
                  width: isSelected ? 1.4 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isToday ? 'Today' : _weekdayFormat.format(day),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _dayFormat.format(day),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: isSelected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurface,
                    ),
                  ),
                  Text(
                    _monthFormat.format(day),
                    style: TextStyle(
                      fontSize: 11,
                      color: isSelected
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  static bool _isToday(DateTime day) {
    final now = DateTime.now();
    return day.year == now.year && day.month == now.month && day.day == now.day;
  }
}

class _NextTideBanner extends StatelessWidget {
  const _NextTideBanner({
    required this.next,
    required this.levelNow,
    required this.trend,
    required this.locationLabel,
  });

  static final _timeFormat = DateFormat('HH:mm');

  final TideEvent? next;
  final double? levelNow;
  final int trend;
  final String locationLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();

    IconData trendIcon = Icons.swap_vert;
    if (trend > 0) {
      trendIcon = Icons.north;
    } else if (trend < 0) {
      trendIcon = Icons.south;
    }

    String headline;
    String detail;

    final nextTide = next;
    if (nextTide == null) {
      headline = 'Tide model available';
      detail = 'No turning points found in the current forecast window.';
    } else {
      final remaining = nextTide.time.difference(now);
      final hours = remaining.inMinutes ~/ 60;
      final minutes = remaining.inMinutes % 60;

      String inPhrase;
      if (remaining.isNegative) {
        inPhrase = 'about now';
      } else if (hours > 0) {
        inPhrase = 'in $hours h $minutes min';
      } else {
        inPhrase = 'in $minutes min';
      }

      headline = '${nextTide.label} $inPhrase';
      detail =
          '${nextTide.label} at ${_timeFormat.format(nextTide.time)} · '
          '${nextTide.heightMsl.toStringAsFixed(2)} m';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary,
            scheme.primary.withValues(alpha: 0.72),
            scheme.tertiary,
          ],
        ),
      ),
      child: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.place, color: scheme.onPrimary, size: 16),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    locationLabel,
                    style: TextStyle(
                      color: scheme.onPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (levelNow != null)
                  Text(
                    'Sea ${levelNow!.toStringAsFixed(2)} m',
                    style: TextStyle(
                      color: scheme.onPrimary.withValues(alpha: 0.9),
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(trendIcon, color: scheme.onPrimary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        headline,
                        style: TextStyle(
                          color: scheme.onPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        detail,
                        style: TextStyle(
                          color: scheme.onPrimary.withValues(alpha: 0.9),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TideRow extends StatefulWidget {
  const _TideRow({
    required this.tide,
    required this.isNext,
    required this.locationName,
  });

  final TideEvent tide;
  final bool isNext;
  final String locationName;

  @override
  State<_TideRow> createState() => _TideRowState();
}

class _TideRowState extends State<_TideRow> {
  static final _timeFormat = DateFormat('HH:mm');
  static final _dayTimeFormat = DateFormat('EEE, MMM d · HH:mm');

  bool _scheduled = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadScheduled();
  }

  @override
  void didUpdateWidget(covariant _TideRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tide.time != widget.tide.time ||
        oldWidget.tide.isHigh != widget.tide.isHigh) {
      _loadScheduled();
    }
  }

  Future<void> _loadScheduled() async {
    final scheduled = await TideNotificationService.instance.isScheduled(
      widget.tide,
    );
    if (!mounted) return;
    setState(() => _scheduled = scheduled);
  }

  Future<void> _toggleReminder() async {
    if (_busy) return;
    setState(() => _busy = true);
    final service = TideNotificationService.instance;
    try {
      if (_scheduled) {
        await service.cancelTideReminder(widget.tide);
        if (!mounted) return;
        setState(() => _scheduled = false);
        _showSnack('Reminder removed.');
      } else {
        final result = await service.scheduleTideReminder(
          widget.tide,
          locationName: widget.locationName,
        );
        if (!mounted) return;
        if (result.ok) {
          setState(() => _scheduled = true);
        }
        _showSnack(result.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tide = widget.tide;
    final color = tide.isHigh ? scheme.primary : scheme.tertiary;
    final isPast = tide.time.isBefore(DateTime.now());

    final timeLabel = _isToday(tide.time)
        ? 'Today at ${_timeFormat.format(tide.time)}'
        : _dayTimeFormat.format(tide.time);

    return Card(
      elevation: 0,
      color: widget.isNext
          ? scheme.primaryContainer.withValues(alpha: 0.4)
          : null,
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: ListTile(
        dense: true,
        leading: Icon(tide.isHigh ? Icons.north : Icons.south, color: color),
        title: Text(
          '${tide.label} · ${tide.heightMsl.toStringAsFixed(2)} m',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(timeLabel),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.isNext)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Pill(label: 'Next', color: Colors.teal),
              ),
            IconButton(
              tooltip: isPast
                  ? 'This tide has passed'
                  : (_scheduled
                        ? 'Remove reminder'
                        : 'Remind me 30 min before'),
              onPressed: (isPast || _busy) ? null : _toggleReminder,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      _scheduled
                          ? Icons.notifications_active
                          : Icons.notification_add_outlined,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static bool _isToday(DateTime time) {
    final now = DateTime.now();
    return time.year == now.year &&
        time.month == now.month &&
        time.day == now.day;
  }
}

class _WaveCard extends StatelessWidget {
  const _WaveCard({required this.marine});

  final MarineData marine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final current = marine.current;
    final waveDirection = current.waveDirection;

    String waveHeightLabel = '—';
    if (current.waveHeight != null) {
      waveHeightLabel = '${current.waveHeight!.toStringAsFixed(1)} m';
    }

    String directionLabel = 'Direction unknown';
    if (waveDirection != null) {
      directionLabel = 'Waves from ${compass16(waveDirection)}';
    }

    String wavePeriodLabel = '—';
    if (current.wavePeriod != null) {
      wavePeriodLabel = '${current.wavePeriod!.round()} s';
    }

    String seaTempLabel = '—';
    if (current.seaSurfaceTemperature != null) {
      seaTempLabel = '${current.seaSurfaceTemperature!.toStringAsFixed(1)} °C';
    }

    String currentLabel = '—';
    if (current.oceanCurrentVelocity != null) {
      currentLabel = '${current.oceanCurrentVelocity!.toStringAsFixed(1)} km/h';
    }

    String? currentDirectionLabel;
    if (current.oceanCurrentDirection != null) {
      currentDirectionLabel =
          'towards ${compass16(current.oceanCurrentDirection!)}';
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CompassDial(
              direction: waveDirection ?? 0,
              size: 112,
              color: scheme.secondary,
              center: Text(
                waveHeightLabel,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              caption: Text(
                directionLabel,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: ConditionTile(
                          icon: Icons.av_timer,
                          label: 'Wave period',
                          value: wavePeriodLabel,
                        ),
                      ),
                      Expanded(
                        child: ConditionTile(
                          icon: Icons.thermostat,
                          label: 'Sea temperature',
                          value: seaTempLabel,
                        ),
                      ),
                    ],
                  ),
                  ConditionTile(
                    icon: Icons.water,
                    label: 'Ocean current',
                    value: currentLabel,
                    sublabel: currentDirectionLabel,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WindHourlyChart extends StatelessWidget {
  const _WindHourlyChart({required this.weather});

  static final _timeFormat = DateFormat('HH:mm');

  final WeatherData weather;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final hourly = weather.hourly;
    final startIndex = hourly.indexOfNearestHour(weather.current.time);

    final windSpots = <FlSpot>[];
    final gustSpots = <FlSpot>[];
    double maxVal = 10;
    for (var i = startIndex; i < hourly.length && i <= startIndex + 24; i++) {
      final wind = hourly.windSpeed[i];
      final gust = hourly.windGusts[i];
      final x = (i - startIndex).toDouble();
      if (wind != null) {
        windSpots.add(FlSpot(x, wind));
        if (wind > maxVal) maxVal = wind;
      }
      if (gust != null) {
        gustSpots.add(FlSpot(x, gust));
        if (gust > maxVal) maxVal = gust;
      }
    }
    if (windSpots.length < 2) return const SizedBox.shrink();

    final yMax = ((maxVal / 5).ceil() * 5).toDouble().clamp(10, 200).toDouble();

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 14,
              children: [
                _LegendDot(color: scheme.primary, label: 'Wind (km/h)'),
                _LegendDot(color: scheme.tertiary, label: 'Gusts (km/h)'),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 170,
              child: RepaintBoundary(
                child: LineChart(
                  duration: Duration.zero,
                  LineChartData(
                    minY: 0,
                    maxY: yMax,
                    minX: 0,
                    maxX: 24,
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: 10,
                      getDrawingHorizontalLine: (v) => FlLine(
                        color: scheme.outlineVariant.withValues(alpha: 0.5),
                        strokeWidth: 0.8,
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 28,
                          interval: 10,
                          getTitlesWidget: (value, meta) => SideTitleWidget(
                            meta: meta,
                            child: Text(
                              value.round().toString(),
                              style: textTheme.bodySmall,
                            ),
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 24,
                          interval: 6,
                          getTitlesWidget: (value, meta) {
                            if (value % 6 != 0) return const SizedBox.shrink();
                            final i = startIndex + value.toInt();
                            if (i < 0 || i >= hourly.length) {
                              return const SizedBox.shrink();
                            }
                            return SideTitleWidget(
                              meta: meta,
                              child: Text(
                                _timeFormat.format(hourly.time[i]),
                                style: textTheme.bodySmall,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: windSpots,
                        isCurved: true,
                        curveSmoothness: 0.3,
                        preventCurveOverShooting: true,
                        barWidth: 2.2,
                        color: scheme.primary,
                        dotData: const FlDotData(show: false),
                      ),
                      LineChartBarData(
                        spots: gustSpots,
                        isCurved: true,
                        curveSmoothness: 0.3,
                        preventCurveOverShooting: true,
                        barWidth: 2.0,
                        dashArray: const [6, 4],
                        color: scheme.tertiary,
                        dotData: const FlDotData(show: false),
                      ),
                    ],
                    lineTouchData: const LineTouchData(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
