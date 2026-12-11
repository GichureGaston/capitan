import 'package:material_ui/material_ui.dart';

/// Subtle fade + upward slide for first render.
class Appear extends StatelessWidget {
  const Appear({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 360),
    this.yOffset = 10,
  });

  final Widget child;
  final Duration delay;
  final Duration duration;
  final double yOffset;

  @override
  Widget build(BuildContext context) {
    final totalMs = delay.inMilliseconds + duration.inMilliseconds;
    final safeTotal = totalMs <= 0 ? 1 : totalMs;
    final begin = delay.inMilliseconds / safeTotal;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: safeTotal),
      curve: Interval(begin.clamp(0.0, 0.99), 1.0, curve: Curves.easeOutCubic),
      child: child,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, (1 - value) * yOffset),
            child: child,
          ),
        );
      },
    );
  }
}