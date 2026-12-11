import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../app_bloc.dart';
import '../models/marine_data.dart';
import '../models/sea_location.dart';
import '../models/weather_data.dart';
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
  int _windowHours = 48;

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

    final tideRows = <Widget>[];
    for (final tide in upcoming.take(6)) {
      tideRows.add(_TideRow(tide: tide, isNext: tide == next));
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
        const SectionHeader('Sea level (tides)', icon: Icons.waves),
        Card(
          elevation: 0,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 6, 10, 6),
            child: Column(
              children: [
                TideChart(hourly: hourly, from: now, windowHours: _windowHours),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 24, label: Text('24 h')),
                    ButtonSegment(value: 48, label: Text('48 h')),
                    ButtonSegment(value: 168, label: Text('7 d')),
                  ],
                  selected: {_windowHours},
                  onSelectionChanged: (selection) =>
                      setState(() => _windowHours = selection.first),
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
        const SectionHeader('Upcoming tides', icon: Icons.update),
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

class _TideRow extends StatelessWidget {
  const _TideRow({required this.tide, required this.isNext});

  static final _timeFormat = DateFormat('HH:mm');
  static final _dayTimeFormat = DateFormat('EEE HH:mm');

  final TideEvent tide;
  final bool isNext;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = tide.isHigh ? scheme.primary : scheme.tertiary;

    return Card(
      elevation: 0,
      color: isNext ? scheme.primaryContainer.withValues(alpha: 0.4) : null,
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: ListTile(
        dense: true,
        leading: Icon(tide.isHigh ? Icons.north : Icons.south, color: color),
        title: Text(
          '${tide.label} · ${tide.heightMsl.toStringAsFixed(2)} m',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: isTextToday(tide.time)
            ? Text('Today at ${_timeFormat.format(tide.time)}')
            : Text(_dayTimeFormat.format(tide.time)),
        trailing: isNext ? const Pill(label: 'Next', color: Colors.teal) : null,
      ),
    );
  }

  static bool isTextToday(DateTime time) {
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
