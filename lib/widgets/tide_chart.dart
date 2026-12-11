import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../models/marine_data.dart';

class TideChart extends StatefulWidget {
  const TideChart({
    super.key,
    required this.hourly,
    required this.from,
    required this.windowHours,
    this.height = 220,
    this.focusAt,
  });

  final MarineHourly hourly;
  final DateTime from;
  final int windowHours;
  final double height;

  /// When set, the chart auto-scrolls so this time is visible (with some
  /// leading context). Useful for showing "now" or the start of a selected day.
  final DateTime? focusAt;

  @override
  State<TideChart> createState() => _TideChartState();
}

class _TideChartState extends State<TideChart> {
  static final _timeFormat = DateFormat('HH:mm');
  static final _dayFormat = DateFormat('EEE');
  static final _dayTimeFormat = DateFormat('EEE HH:mm');

  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToFocus());
  }

  @override
  void didUpdateWidget(covariant TideChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.from != widget.from ||
        oldWidget.windowHours != widget.windowHours ||
        oldWidget.focusAt != widget.focusAt) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToFocus());
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _jumpToFocus() {
    if (!_scrollController.hasClients) return;
    final focus = widget.focusAt;
    if (focus == null) return;
    final startIndex = widget.hourly.indexOfNearestHour(widget.from);
    final focusIndex = widget.hourly.indexOfNearestHour(focus);
    final hourOffset = (focusIndex - startIndex).toDouble().clamp(
      0.0,
      widget.windowHours.toDouble(),
    );
    final pxPerHour = _pixelsPerHour(widget.windowHours);
    // Leave ~2 hours of context visible to the left of the focus point.
    final target = ((hourOffset - 2) * pxPerHour).clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.jumpTo(target);
  }

  static double _pixelsPerHour(int windowHours) {
    if (windowHours <= 24) return 24;
    if (windowHours <= 48) return 18;
    if (windowHours <= 72) return 14;
    return 10;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final hourly = widget.hourly;

    final startIndex = hourly.indexOfNearestHour(widget.from);
    final spots = <FlSpot>[];
    double? minY;
    double? maxY;
    for (
      var i = startIndex;
      i < hourly.length && i <= startIndex + widget.windowHours;
      i++
    ) {
      final level = hourly.seaLevelHeightMsl[i];
      if (level == null) continue;
      final hoursFromStart = (i - startIndex).toDouble();
      spots.add(FlSpot(hoursFromStart, level));
      if (minY == null || level < minY) minY = level;
      if (maxY == null || level > maxY) maxY = level;
    }
    if (spots.length < 3) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            'No tide data for this window.',
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final dataMin = minY ?? 0;
    final dataMax = maxY ?? 1;
    final range = (dataMax - dataMin).abs().clamp(0.2, 100.0);
    final yPadding = range * 0.22;
    final yMin = dataMin - yPadding;
    final yMax = dataMax + yPadding;

    double tickInterval;
    double labelInterval;
    if (widget.windowHours <= 24) {
      tickInterval = 3.0;
      labelInterval = 3.0;
    } else if (widget.windowHours <= 48) {
      tickInterval = 3.0;
      labelInterval = 6.0;
    } else if (widget.windowHours <= 72) {
      tickInterval = 6.0;
      labelInterval = 6.0;
    } else {
      tickInterval = 12.0;
      labelInterval = 24.0;
    }

    final pxPerHour = _pixelsPerHour(widget.windowHours);
    final chartWidth = (widget.windowHours * pxPerHour)
        .clamp(320.0, 4000.0)
        .toDouble();

    final nowIndex = hourly.indexOfNearestHour(DateTime.now());
    final nowX = (nowIndex - startIndex).toDouble();
    final showNow =
        nowX >= 0 && nowX <= widget.windowHours.toDouble() && nowIndex >= 0;

    return SizedBox(
      height: widget.height,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Row(
                children: [
                  Icon(Icons.swap_horiz, size: 14, color: scheme.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Scroll to see earlier or later tides',
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (showNow) _NowLegend(color: scheme.error),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: _scrollController,
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.only(left: 4, right: 14),
                child: SizedBox(
                  width: chartWidth,
                  child: RepaintBoundary(
                    child: LineChart(
                      duration: Duration.zero,
                      LineChartData(
                        minY: yMin,
                        maxY: yMax,
                        minX: 0,
                        maxX: widget.windowHours.toDouble(),
                        clipData: const FlClipData.all(),
                        gridData: FlGridData(
                          show: true,
                          drawVerticalLine: true,
                          verticalInterval: tickInterval,
                          horizontalInterval: _yInterval(range),
                          getDrawingHorizontalLine: (v) => FlLine(
                            color: scheme.outlineVariant.withValues(
                              alpha: 0.35,
                            ),
                            strokeWidth: 0.8,
                          ),
                          getDrawingVerticalLine: (v) => FlLine(
                            color: scheme.outlineVariant.withValues(
                              alpha: 0.25,
                            ),
                            strokeWidth: 0.8,
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        extraLinesData: ExtraLinesData(
                          verticalLines: [
                            if (showNow)
                              VerticalLine(
                                x: nowX,
                                color: scheme.error.withValues(alpha: 0.7),
                                strokeWidth: 1.4,
                                dashArray: const [5, 4],
                                label: VerticalLineLabel(
                                  show: true,
                                  alignment: Alignment.topRight,
                                  padding: const EdgeInsets.only(
                                    left: 4,
                                    bottom: 2,
                                  ),
                                  style: textTheme.labelSmall?.copyWith(
                                    color: scheme.error,
                                    fontWeight: FontWeight.w700,
                                  ),
                                  labelResolver: (_) => 'Now',
                                ),
                              ),
                          ],
                        ),
                        titlesData: FlTitlesData(
                          topTitles: const AxisTitles(),
                          rightTitles: const AxisTitles(),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 36,
                              interval: _yInterval(range),
                              getTitlesWidget: (value, meta) {
                                if (value == meta.min || value == meta.max) {
                                  return const SizedBox.shrink();
                                }
                                return SideTitleWidget(
                                  meta: meta,
                                  child: Text(
                                    value.toStringAsFixed(1),
                                    style: textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 30,
                              interval: tickInterval,
                              getTitlesWidget: (value, meta) {
                                if (value % tickInterval != 0) {
                                  return const SizedBox.shrink();
                                }
                                final hourIndex = startIndex + value.round();
                                if (hourIndex < 0 ||
                                    hourIndex >= hourly.length) {
                                  return const SizedBox.shrink();
                                }
                                final time = hourly.time[hourIndex];
                                final showDay = widget.windowHours > 48 ||
                                    value == 0 ||
                                    (time.hour == 0);
                                final label = showDay
                                    ? (widget.windowHours > 48
                                          ? _dayFormat.format(time)
                                          : '${_dayFormat.format(time)} ${_timeFormat.format(time)}')
                                    : _timeFormat.format(time);

                                // For 7-day view show day labels at day boundaries.
                                final display = (widget.windowHours > 48)
                                    ? (time.hour == 0
                                          ? _dayFormat.format(time)
                                          : '')
                                    : (value % labelInterval == 0
                                          ? label
                                          : '');

                                if (display.isEmpty) {
                                  return const SizedBox.shrink();
                                }

                                return SideTitleWidget(
                                  meta: meta,
                                  child: Text(
                                    display,
                                    style: textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 11,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            isCurved: true,
                            curveSmoothness: 0.32,
                            preventCurveOverShooting: true,
                            barWidth: 2.8,
                            isStrokeCapRound: true,
                            color: scheme.primary,
                            dotData: FlDotData(
                              show: false,
                              getDotPainter: (spot, percent, bar, index) =>
                                  FlDotCirclePainter(
                                    radius: 3,
                                    color: scheme.primary,
                                    strokeWidth: 1.5,
                                    strokeColor: scheme.surface,
                                  ),
                            ),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  scheme.primary.withValues(alpha: 0.28),
                                  scheme.tertiary.withValues(alpha: 0.03),
                                ],
                              ),
                            ),
                          ),
                        ],
                        lineTouchData: LineTouchData(
                          handleBuiltInTouches: true,
                          touchTooltipData: LineTouchTooltipData(
                            fitInsideHorizontally: true,
                            fitInsideVertically: true,
                            getTooltipColor: (_) =>
                                scheme.inverseSurface.withValues(alpha: 0.92),
                            getTooltipItems: (touchedSpots) {
                              return touchedSpots.map((spot) {
                                final hourIndex =
                                    startIndex + spot.x.round();
                                final time =
                                    (hourIndex >= 0 && hourIndex < hourly.length)
                                    ? hourly.time[hourIndex]
                                    : null;
                                final when = time == null
                                    ? ''
                                    : _dayTimeFormat.format(time);
                                return LineTooltipItem(
                                  '${spot.y.toStringAsFixed(2)} m',
                                  textTheme.bodySmall!.copyWith(
                                    color: scheme.onInverseSurface,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  children: [
                                    if (when.isNotEmpty)
                                      TextSpan(
                                        text: '\n$when',
                                        style: textTheme.labelSmall?.copyWith(
                                          color: scheme.onInverseSurface
                                              .withValues(alpha: 0.85),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                  ],
                                );
                              }).toList();
                            },
                          ),
                          getTouchedSpotIndicator: (barData, spotIndexes) {
                            return spotIndexes.map((index) {
                              return TouchedSpotIndicatorData(
                                FlLine(
                                  color: scheme.primary.withValues(alpha: 0.35),
                                  strokeWidth: 1.2,
                                  dashArray: const [4, 4],
                                ),
                                FlDotData(
                                  show: true,
                                  getDotPainter:
                                      (spot, percent, bar, index) =>
                                          FlDotCirclePainter(
                                            radius: 4,
                                            color: scheme.primary,
                                            strokeWidth: 2,
                                            strokeColor: scheme.surface,
                                          ),
                                ),
                              );
                            }).toList();
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static double _yInterval(double range) {
    if (range <= 0.6) return 0.1;
    if (range <= 1.5) return 0.2;
    if (range <= 3) return 0.5;
    return 1.0;
  }
}

class _NowLegend extends StatelessWidget {
  const _NowLegend({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 2,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          'Now',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
