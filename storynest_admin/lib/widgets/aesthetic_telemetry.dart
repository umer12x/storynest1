import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Bright daylight aurora + subtle dot-grid backdrop for executive admin console.
class AuroraMeshBackdrop extends StatefulWidget {
  const AuroraMeshBackdrop({super.key});

  @override
  State<AuroraMeshBackdrop> createState() => _AuroraMeshBackdropState();
}

class _AuroraMeshBackdropState extends State<AuroraMeshBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFFF6F2FF), Color(0xFFEDE8FF), Color(0xFFFDF4FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value * math.pi * 2;
          return Stack(
            fit: StackFit.expand,
            children: [
              Positioned(
                top: -120 + math.sin(t) * 28,
                left: -100 + math.cos(t) * 30,
                child: _GlowOrb(
                  diameter: 460,
                  color: const Color(0xFF8B5CF6).withValues(alpha: 0.16),
                ),
              ),
              Positioned(
                top: 90 + math.cos(t * 0.8) * 32,
                right: -120 + math.sin(t * 0.8) * 24,
                child: _GlowOrb(
                  diameter: 420,
                  color: const Color(0xFFC084FC).withValues(alpha: 0.16),
                ),
              ),
              Positioned(
                bottom: -140 + math.sin(t + 1.5) * 24,
                left: 160 + math.cos(t + 1.5) * 34,
                child: _GlowOrb(
                  diameter: 380,
                  color: const Color(0xFFEC4899).withValues(alpha: 0.09),
                ),
              ),
              CustomPaint(painter: _SubtleGridPainter()),
            ],
          );
        },
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double diameter;
  final Color color;

  const _GlowOrb({required this.diameter, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

class _SubtleGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFA78BFA).withValues(alpha: 0.24)
      ..strokeWidth = 1;
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      for (double y = 0; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 0.95, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Crisp elevated white-lavender frost card with soft purple border and hover lift.
class GlassSurfaceCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? accentColor;
  final double borderRadius;
  final bool enableHover;
  final VoidCallback? onTap;

  const GlassSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.accentColor,
    this.borderRadius = 20,
    this.enableHover = false,
    this.onTap,
  });

  @override
  State<GlassSurfaceCard> createState() => _GlassSurfaceCardState();
}

class _GlassSurfaceCardState extends State<GlassSurfaceCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final accent = widget.accentColor ?? const Color(0xFF7C3AED);
    final borderColor = _hovered
        ? accent.withValues(alpha: 0.5)
        : const Color(0xFFDDD6FE);

    Widget content = AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      transform: _hovered && widget.enableHover
          ? Matrix4.translationValues(0.0, -2.0, 0.0)
          : Matrix4.identity(),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        color: Colors.white.withValues(alpha: 0.95),
        border: Border.all(color: borderColor, width: _hovered ? 1.35 : 1.0),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: _hovered ? 0.16 : 0.09),
            blurRadius: _hovered ? 24 : 18,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: const Color(0xFF4C1D95).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Padding(
            padding: widget.padding,
            child: widget.child,
          ),
        ),
      ),
    );

    if (widget.onTap != null) {
      content = InkWell(
        onTap: widget.onTap,
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: content,
      );
    }

    if (!widget.enableHover && widget.onTap == null) {
      return content;
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: content,
    );
  }
}

/// Autonomous Watchdog Monitor card with sweeping 60 FPS radar, countdown bar, and live rotating status feed.
class AutoPilotWatchdogCard extends StatefulWidget {
  final bool autoEnabled;
  final int secondsRemaining;
  final int cycleDurationSeconds;
  final List<String> feedMessages;
  final int onlineServices;
  final int totalServices;
  final VoidCallback onToggleAuto;
  final VoidCallback onSyncNow;

  const AutoPilotWatchdogCard({
    super.key,
    required this.autoEnabled,
    required this.secondsRemaining,
    required this.cycleDurationSeconds,
    required this.feedMessages,
    required this.onlineServices,
    required this.totalServices,
    required this.onToggleAuto,
    required this.onSyncNow,
  });

  @override
  State<AutoPilotWatchdogCard> createState() => _AutoPilotWatchdogCardState();
}

class _AutoPilotWatchdogCardState extends State<AutoPilotWatchdogCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _radarController;
  int _feedIndex = 0;

  @override
  void initState() {
    super.initState();
    _radarController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void didUpdateWidget(covariant AutoPilotWatchdogCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.secondsRemaining != oldWidget.secondsRemaining &&
        widget.secondsRemaining % 4 == 0 &&
        widget.feedMessages.isNotEmpty) {
      _feedIndex = (_feedIndex + 1) % widget.feedMessages.length;
    }
  }

  @override
  void dispose() {
    _radarController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.autoEnabled ? const Color(0xFF059669) : const Color(0xFFD97706);
    final msg = widget.feedMessages.isEmpty
        ? 'Autonomous guardrails monitoring cloud endpoints & stories'
        : widget.feedMessages[_feedIndex % widget.feedMessages.length];
    final ratio = widget.cycleDurationSeconds <= 0
        ? 1.0
        : (1.0 - (widget.secondsRemaining / widget.cycleDurationSeconds)).clamp(0.05, 1.0);

    return GlassSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      borderRadius: 18,
      accentColor: activeColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Animated sweeping sonar radar orb
              SizedBox(
                width: 40,
                height: 40,
                child: AnimatedBuilder(
                  animation: _radarController,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _RadarSweepPainter(
                        progress: widget.autoEnabled ? _radarController.value : 0.2,
                        color: activeColor,
                        isRunning: widget.autoEnabled,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: activeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedPulseBeacon(color: activeColor, size: 7),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  widget.autoEnabled ? 'AUTO-MONITOR ON' : 'MONITOR PAUSED',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.jetBrainsMono(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    color: activeColor,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${widget.onlineServices}/${widget.totalServices} Live',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 10.5,
                            color: const Color(0xFF475569),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 350),
                      switchInCurve: Curves.easeOutCubic,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.25),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      ),
                      child: Align(
                        key: ValueKey(msg),
                        alignment: Alignment.centerLeft,
                        child: Text(
                          msg,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF1E1038),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Quick pause/resume + instant sync buttons
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: widget.autoEnabled ? 'Pause Auto-Monitor' : 'Resume Auto-Monitor',
                    onPressed: widget.onToggleAuto,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    icon: Icon(
                      widget.autoEnabled ? Icons.pause_circle_filled_rounded : Icons.play_circle_filled_rounded,
                      color: activeColor,
                      size: 22,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sync Telemetry Now',
                    onPressed: widget.onSyncNow,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    icon: const Icon(Icons.sync_rounded, color: Color(0xFF4F46E5), size: 20),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: widget.autoEnabled ? ratio : 0.0,
                    minHeight: 4.5,
                    backgroundColor: const Color(0xFFDDD6FE),
                    valueColor: AlwaysStoppedAnimation<Color>(activeColor),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                widget.autoEnabled ? 'Next sweep ${widget.secondsRemaining}s' : 'Manual mode',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 10,
                  color: const Color(0xFF64748B),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RadarSweepPainter extends CustomPainter {
  final double progress;
  final Color color;
  final bool isRunning;

  const _RadarSweepPainter({
    required this.progress,
    required this.color,
    required this.isRunning,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) / 2 - 2;

    canvas.drawCircle(center, r, Paint()..color = color.withValues(alpha: 0.08));
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = color.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    canvas.drawCircle(
      center,
      r * 0.55,
      Paint()
        ..color = color.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    if (isRunning) {
      final angle = progress * math.pi * 2 - math.pi / 2;
      final rect = Rect.fromCircle(center: center, radius: r);
      canvas.drawArc(
        rect,
        angle - 0.9,
        0.9,
        true,
        Paint()
          ..shader = SweepGradient(
            startAngle: angle - 0.9,
            endAngle: angle,
            colors: [color.withValues(alpha: 0.0), color.withValues(alpha: 0.42)],
          ).createShader(rect),
      );
      final tip = Offset(center.dx + r * math.cos(angle), center.dy + r * math.sin(angle));
      canvas.drawLine(
        center,
        tip,
        Paint()
          ..color = color
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.drawCircle(center, 3.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _RadarSweepPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.color != color || oldDelegate.isRunning != isRunning;
}

/// Smooth Bezier sparkline curve with animated live comet tracer inside KPI cards.
class KpiSparkline extends StatefulWidget {
  final List<double> points;
  final Color color;
  final double height;

  const KpiSparkline({
    super.key,
    required this.points,
    required this.color,
    this.height = 28,
  });

  @override
  State<KpiSparkline> createState() => _KpiSparklineState();
}

class _KpiSparklineState extends State<KpiSparkline>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: AnimatedBuilder(
        animation: _pulseController,
        builder: (context, _) {
          return CustomPaint(
            painter: _SparklinePainter(
              points: widget.points,
              color: widget.color,
              progress: _pulseController.value,
            ),
          );
        },
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<double> points;
  final Color color;
  final double progress;

  const _SparklinePainter({
    required this.points,
    required this.color,
    required this.progress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || size.width <= 0 || size.height <= 0) return;

    final minVal = points.reduce(math.min);
    final maxVal = points.reduce(math.max);
    final span = (maxVal - minVal).abs() < 0.001 ? 1.0 : (maxVal - minVal);

    final offsets = <Offset>[];
    for (int i = 0; i < points.length; i++) {
      final x = (i / (points.length - 1)) * size.width;
      final norm = (points[i] - minVal) / span;
      final y = size.height - (norm * (size.height - 6) + 3);
      offsets.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (int i = 0; i < offsets.length - 1; i++) {
      final p0 = offsets[i];
      final p1 = offsets[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(offsets.last.dx, size.height)
      ..lineTo(offsets.first.dx, size.height)
      ..close();

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: 0.22),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = color
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(linePath, strokePaint);

    // Travelling comet pulse along the sparkline trajectory.
    for (final metric in linePath.computeMetrics()) {
      final pos = metric.getTangentForOffset(metric.length * progress)?.position;
      if (pos != null) {
        canvas.drawCircle(pos, 5.2, Paint()..color = color.withValues(alpha: 0.30));
        canvas.drawCircle(pos, 2.5, Paint()..color = color);
      }
    }

    final last = offsets.last;
    final haloR = 4.5 + math.sin(progress * math.pi * 2) * 1.4;
    canvas.drawCircle(last, haloR, Paint()..color = color.withValues(alpha: 0.30));
    canvas.drawCircle(last, 2.6, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.points != points ||
        oldDelegate.progress != progress;
  }
}

/// Pulsing live ripple beacon for active services, flags, and telemetry feeds.
class AnimatedPulseBeacon extends StatefulWidget {
  final Color color;
  final double size;

  const AnimatedPulseBeacon({
    super.key,
    required this.color,
    this.size = 10,
  });

  @override
  State<AnimatedPulseBeacon> createState() => _AnimatedPulseBeaconState();
}

class _AnimatedPulseBeaconState extends State<AnimatedPulseBeacon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size * 1.6,
      height: widget.size * 1.6,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final p = _controller.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: 0.7 + p * 0.9,
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: widget.color.withValues(alpha: (1 - p) * 0.45),
                  ),
                ),
              ),
              Container(
                width: widget.size * 0.65,
                height: widget.size * 0.65,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                  boxShadow: [
                    BoxShadow(color: widget.color.withValues(alpha: 0.45), blurRadius: 5),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Data class for visualizing endpoint telemetry inside [EndpointLatencyBarChart].
class EndpointBarDatum {
  final String label;
  final int latencyMs;
  final bool isOnline;
  final Color color;

  const EndpointBarDatum({
    required this.label,
    required this.latencyMs,
    required this.isOnline,
    required this.color,
  });
}

/// Executive endpoint latency bar chart with animated fills and health thresholds.
class EndpointLatencyBarChart extends StatelessWidget {
  final List<EndpointBarDatum> items;

  const EndpointLatencyBarChart({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    final maxMs = items.fold<int>(250, (prev, e) => math.max(prev, e.latencyMs));

    return GlassSurfaceCard(
      accentColor: const Color(0xFF0284C7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.bar_chart_rounded, color: Color(0xFF0284C7), size: 18),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Endpoint Latency Profile',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1E1038),
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                'REAL-TIME MS',
                style: GoogleFonts.jetBrainsMono(
                  color: const Color(0xFF0284C7),
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final item in items) ...[
            _buildRow(item, maxMs),
            const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _buildRow(EndpointBarDatum item, int maxMs) {
    final ratio = item.latencyMs <= 0 ? 0.08 : (item.latencyMs / maxMs).clamp(0.08, 1.0);
    final barColor = !item.isOnline
        ? const Color(0xFFDC2626)
        : item.latencyMs < 300
            ? const Color(0xFF059669)
            : item.latencyMs < 650
                ? const Color(0xFFD97706)
                : const Color(0xFFEA580C);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: item.isOnline ? barColor : const Color(0xFFDC2626),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        color: const Color(0xFF334155),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              item.isOnline ? '${item.latencyMs} ms' : 'FALLBACK',
              style: GoogleFonts.jetBrainsMono(
                color: barColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (context, constraints) {
            return Container(
              height: 7,
              decoration: BoxDecoration(
                color: const Color(0xFFDDD6FE),
                borderRadius: BorderRadius.circular(99),
              ),
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 550),
                curve: Curves.easeOutCubic,
                width: constraints.maxWidth * ratio,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [item.color.withValues(alpha: 0.85), barColor],
                  ),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

/// Circular sweep gauge displaying overall story safety pass percentage.
class SafetyPostureRing extends StatelessWidget {
  final int totalStories;
  final int flaggedCount;

  const SafetyPostureRing({
    super.key,
    required this.totalStories,
    required this.flaggedCount,
  });

  @override
  Widget build(BuildContext context) {
    final cleanRatio = totalStories <= 0
        ? 1.0
        : ((totalStories - flaggedCount) / totalStories).clamp(0.0, 1.0);
    final pct = (cleanRatio * 100).round();
    final ringColor = flaggedCount > 0 ? const Color(0xFFDC2626) : const Color(0xFF059669);

    return SizedBox(
      width: 78,
      height: 78,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: cleanRatio),
        duration: const Duration(milliseconds: 850),
        curve: Curves.easeOutCubic,
        builder: (context, animRatio, child) => CustomPaint(
          painter: _RingGaugePainter(ratio: animRatio, color: ringColor),
          child: child,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$pct%',
                style: GoogleFonts.spaceGrotesk(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1E1038),
                  height: 1.0,
                ),
              ),
              Text(
                'SAFE',
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 8.5,
                  fontWeight: FontWeight.bold,
                  color: ringColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  final double ratio;
  final Color color;

  const _RingGaugePainter({required this.ratio, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - 5;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = const Color(0xFFDDD6FE)
        ..strokeWidth = 6.5
        ..style = PaintingStyle.stroke,
    );

    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * ratio,
      false,
      Paint()
        ..color = color
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _RingGaugePainter oldDelegate) {
    return oldDelegate.ratio != ratio || oldDelegate.color != color;
  }
}

/// Rotating orbital ring emblem wrapping a focal center icon or animation.
class OrbitalTelemetryHalo extends StatefulWidget {
  final Widget child;
  final double size;
  final Color primaryColor;
  final Color secondaryColor;

  const OrbitalTelemetryHalo({
    super.key,
    required this.child,
    this.size = 160,
    this.primaryColor = const Color(0xFF6D28D9),
    this.secondaryColor = const Color(0xFF0284C7),
  });

  @override
  State<OrbitalTelemetryHalo> createState() => _OrbitalTelemetryHaloState();
}

class _OrbitalTelemetryHaloState extends State<OrbitalTelemetryHalo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return CustomPaint(
            painter: _OrbitalHaloPainter(
              progress: _controller.value,
              primaryColor: widget.primaryColor,
              secondaryColor: widget.secondaryColor,
            ),
            child: Center(child: child),
          );
        },
        child: Padding(
          padding: EdgeInsets.all(widget.size * 0.14),
          child: widget.child,
        ),
      ),
    );
  }
}

class _OrbitalHaloPainter extends CustomPainter {
  final double progress;
  final Color primaryColor;
  final Color secondaryColor;

  const _OrbitalHaloPainter({
    required this.progress,
    required this.primaryColor,
    required this.secondaryColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2 - 4;
    final innerRadius = outerRadius * 0.84;

    canvas.drawCircle(
      center,
      innerRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            primaryColor.withValues(alpha: 0.16),
            secondaryColor.withValues(alpha: 0.05),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: outerRadius)),
    );

    final angle = progress * math.pi * 2;
    _drawArcSegment(canvas, center, outerRadius, angle, 1.35, primaryColor);
    _drawArcSegment(canvas, center, outerRadius, angle + math.pi, 1.35, secondaryColor);

    canvas.drawCircle(
      center,
      innerRadius,
      Paint()
        ..color = primaryColor.withValues(alpha: 0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );

    final sat1 = Offset(
      center.dx + outerRadius * math.cos(angle),
      center.dy + outerRadius * math.sin(angle),
    );
    final sat2 = Offset(
      center.dx + innerRadius * math.cos(-angle * 1.4),
      center.dy + innerRadius * math.sin(-angle * 1.4),
    );
    canvas.drawCircle(sat1, 4.5, Paint()..color = primaryColor.withValues(alpha: 0.35));
    canvas.drawCircle(sat1, 2.5, Paint()..color = primaryColor);
    canvas.drawCircle(sat2, 3.2, Paint()..color = secondaryColor);
  }

  void _drawArcSegment(
    Canvas canvas,
    Offset center,
    double radius,
    double startAngle,
    double sweep,
    Color color,
  ) {
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweep,
      false,
      Paint()
        ..color = color.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _OrbitalHaloPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

/// Smoothly interpolates integer counts with tabular Space Grotesk digits.
class AnimatedCountText extends StatelessWidget {
  final int targetValue;
  final TextStyle style;

  const AnimatedCountText({
    super.key,
    required this.targetValue,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: targetValue.toDouble()),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, val, _) {
        return Text(
          val.round().toString(),
          maxLines: 1,
          style: style,
        );
      },
    );
  }
}

/// Per-user story distribution row data for [UserGenerationChartCard].
class UserStoryBarDatum {
  final String label;
  final int cleanCount;
  final int flaggedCount;

  const UserStoryBarDatum({
    required this.label,
    required this.cleanCount,
    required this.flaggedCount,
  });

  int get total => cleanCount + flaggedCount;
}

/// Visual breakdown comparing story volume and safety posture per connected parent.
class UserGenerationChartCard extends StatelessWidget {
  final List<UserStoryBarDatum> items;
  final VoidCallback? onViewAll;

  const UserGenerationChartCard({
    super.key,
    required this.items,
    this.onViewAll,
  });

  @override
  Widget build(BuildContext context) {
    final maxTotal = items.fold<int>(1, (prev, e) => math.max(prev, e.total));

    return GlassSurfaceCard(
      accentColor: const Color(0xFF6D28D9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF6D28D9).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.stacked_bar_chart_rounded, color: Color(0xFF6D28D9), size: 18),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Per-User Output Volume',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.spaceGrotesk(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1E1038),
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _legendDot(const Color(0xFF6D28D9), 'Clean'),
                  const SizedBox(width: 10),
                  _legendDot(const Color(0xFFDC2626), 'Flagged'),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (items.isEmpty)
            Text(
              'No user story activity recorded yet.',
              style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 12.5),
            )
          else
            for (final item in items.take(5)) ...[
              _buildUserBar(item, maxTotal),
              const SizedBox(height: 11),
            ],
          if (onViewAll != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onViewAll,
                icon: const Icon(Icons.arrow_forward_rounded, size: 14, color: Color(0xFF6D28D9)),
                label: Text(
                  'View Connected Users',
                  style: GoogleFonts.plusJakartaSans(
                    color: const Color(0xFF6D28D9),
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: GoogleFonts.plusJakartaSans(color: const Color(0xFF64748B), fontSize: 11)),
      ],
    );
  }

  Widget _buildUserBar(UserStoryBarDatum item, int maxTotal) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  color: const Color(0xFF1E293B),
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              item.flaggedCount > 0
                  ? '${item.total} (${item.flaggedCount} flagged)'
                  : '${item.total} ${item.total == 1 ? 'story' : 'stories'}',
              style: GoogleFonts.jetBrainsMono(
                color: item.flaggedCount > 0 ? const Color(0xFFDC2626) : const Color(0xFF6D28D9),
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        LayoutBuilder(
          builder: (context, constraints) {
            final cleanW = item.total == 0
                ? 0.0
                : (item.cleanCount / maxTotal).clamp(0.0, 1.0) * constraints.maxWidth;
            final flagW = item.total == 0
                ? 0.0
                : (item.flaggedCount / maxTotal).clamp(0.0, 1.0) * constraints.maxWidth;
            return Container(
              height: 8,
              decoration: BoxDecoration(
                color: const Color(0xFFDDD6FE),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                children: [
                  if (cleanW > 0)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 500),
                      width: cleanW,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF6D28D9), Color(0xFF0284C7)],
                        ),
                        borderRadius: BorderRadius.horizontal(
                          left: const Radius.circular(99),
                          right: Radius.circular(flagW > 0 ? 0 : 99),
                        ),
                      ),
                    ),
                  if (flagW > 0)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 500),
                      width: flagW,
                      decoration: BoxDecoration(
                        color: const Color(0xFFDC2626),
                        borderRadius: BorderRadius.horizontal(
                          left: Radius.circular(cleanW > 0 ? 0 : 99),
                          right: const Radius.circular(99),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
