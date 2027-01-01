import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Visual mode of the elevated center orb in [KineticWingBottomBar].
enum DoorDockMode {
  /// Member has not checked in today — shows Icy Cyan + Gold `SCAN`.
  scan,

  /// Member is currently checked in — transforms into Concept F:
  /// 12-segment Cyan-to-Gold progress ring + live elapsed minutes (`42m`)
  /// + rising gold chevrons (`^ ^ SWIPE UP TO FINISH`) with real upward-drag gesture.
  walkOut,

  /// Today's session is completed — shows calm Emerald + Gold `DONE`.
  done,
}

/// Live state driving the elevated center orb in [KineticWingBottomBar].
class DoorDockState {
  const DoorDockState({
    this.mode = DoorDockMode.scan,
    this.elapsedMinutes = 0,
  });

  final DoorDockMode mode;
  final int elapsedMinutes;

  String get elapsedShortLabel {
    final mins = elapsedMinutes.clamp(0, 999);
    if (mins >= 60) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return m == 0 ? '${h}h' : '${h}h ${m}m';
    }
    return '${mins}m';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DoorDockState &&
          other.mode == mode &&
          other.elapsedMinutes == elapsedMinutes;

  @override
  int get hashCode => Object.hash(mode, elapsedMinutes);
}

/// Concept D + Concept F — Sci-Fi Kinetic Wing Arc Bottom Navigation Bar.
/// Dual-curve sculpted architecture:
/// 1) Top glowing horizon beam arcing OVER the central context-aware core.
/// 2) Lower brushed-titanium dock curving DOWN in a concentric U-cradle UNDER the core.
/// 3) Luxury CNC-bezel core that morphs cleanly between `SCAN`, Concept F
///    `SWIPE UP TO FINISH` live-workout progress core, and `DONE`.
class KineticWingBottomBar extends StatefulWidget {
  const KineticWingBottomBar({
    super.key,
    required this.currentIndex,
    required this.onSelectTab,
    required this.onTapScan,
    this.onSwipeUpFinish,
    this.doorState = const DoorDockState(),
  });

  final int currentIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onTapScan;
  final VoidCallback? onSwipeUpFinish;
  final DoorDockState doorState;

  @override
  State<KineticWingBottomBar> createState() => _KineticWingBottomBarState();
}

class _KineticWingBottomBarState extends State<KineticWingBottomBar>
    with TickerProviderStateMixin {
  late final AnimationController _haloCtrl;
  late final AnimationController _pulseCtrl;
  bool _scanPressed = false;

  @override
  void initState() {
    super.initState();
    _haloCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 22),
    )..repeat();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _haloCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final mode = widget.doorState.mode;
    final bool isWalkOut = mode == DoorDockMode.walkOut;

    const double glowHeadroom = 10;
    const double archLift = 38;
    const double dockHeight = 78;
    final totalHeight = glowHeadroom + archLift + dockHeight + bottomInset;
    // Exact center Y of the concentric circular cavity & center core.
    const double coreSize = 72;
    const double coreCenterY = glowHeadroom + archLift + 8;

    final Color primaryAccent;
    final Color secondaryAccent;
    final IconData coreIcon;
    final String coreLabel;
    final Color coreIconTint;
    switch (mode) {
      case DoorDockMode.scan:
        primaryAccent = const Color(0xFF7CEEE2);
        secondaryAccent = const Color(0xFFF0D48A);
        coreIcon = Icons.qr_code_scanner_rounded;
        coreLabel = 'SCAN';
        coreIconTint = const Color(0xFFCFFAFE);
      case DoorDockMode.walkOut:
        primaryAccent = const Color(0xFF7CEEE2);
        secondaryAccent = const Color(0xFFF0D48A);
        coreIcon = Icons.logout_rounded;
        coreLabel = 'LOGOUT';
        coreIconTint = const Color(0xFFFDE68A);
      case DoorDockMode.done:
        primaryAccent = const Color(0xFF34D399);
        secondaryAccent = const Color(0xFFF0D48A);
        coreIcon = Icons.verified_rounded;
        coreLabel = 'DONE';
        coreIconTint = const Color(0xFFD1FAE5);
    }

    return SizedBox(
      height: totalHeight,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          // Dual-Curve Sculpted Wing (Razor-Thin Top Arch + Concentric Lower U-Cradle)
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (_, _) => CustomPaint(
                painter: _KineticWingPainter(
                  glowHeadroom: glowHeadroom,
                  archLift: archLift,
                  coreCenterY: coreCenterY,
                  pulse: _pulseCtrl.value,
                  primaryAccent: primaryAccent,
                  secondaryAccent: secondaryAccent,
                ),
              ),
            ),
          ),

          // 4 Minimal Tabs Flanking the Lower U-Cradle
          Positioned(
            left: 4,
            right: 4,
            bottom: bottomInset + 10,
            height: dockHeight - 16,
            child: Row(
              children: [
                _WingTabItem(
                  icon: Icons.confirmation_number_outlined,
                  activeIcon: Icons.confirmation_number_rounded,
                  label: 'Pass',
                  selected: widget.currentIndex == 0,
                  onTap: () => widget.onSelectTab(0),
                ),
                _WingTabItem(
                  icon: Icons.meeting_room_outlined,
                  activeIcon: Icons.meeting_room_rounded,
                  label: 'Floor QR',
                  selected: widget.currentIndex == 1,
                  onTap: () => widget.onSelectTab(1),
                ),
                const SizedBox(width: 108),
                _WingTabItem(
                  icon: Icons.fitness_center_outlined,
                  activeIcon: Icons.fitness_center_rounded,
                  label: 'PT & Diet',
                  selected: widget.currentIndex == 2,
                  onTap: () => widget.onSelectTab(2),
                ),
                _WingTabItem(
                  icon: Icons.emoji_events_outlined,
                  activeIcon: Icons.emoji_events_rounded,
                  label: 'Fuel & PR',
                  selected: widget.currentIndex == 3,
                  onTap: () => widget.onSelectTab(3),
                ),
              ],
            ),
          ),

          // Center Luxury Machined-Titanium Core (SCAN / LOGOUT / DONE)
          Positioned(
            top: coreCenterY - (coreSize / 2),
            child: GestureDetector(
              key: const ValueKey('customer_dock_qr_orb'),
              onTapDown: (_) => setState(() => _scanPressed = true),
              onTapUp: (_) => setState(() => _scanPressed = false),
              onTapCancel: () => setState(() => _scanPressed = false),
              onTap: () {
                HapticFeedback.mediumImpact();
                widget.onTapScan();
              },
              child: AnimatedScale(
                scale: _scanPressed ? 0.92 : 1.0,
                duration: const Duration(milliseconds: 130),
                curve: Curves.easeOutCubic,
                child: SizedBox(
                  width: coreSize,
                  height: coreSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Machined titanium bezel (running orbits ONLY on SCAN mode)
                      AnimatedBuilder(
                        animation: Listenable.merge([_haloCtrl, _pulseCtrl]),
                        builder: (_, _) => CustomPaint(
                          size: const Size(coreSize, coreSize),
                          painter: _SciFiCorePainter(
                            rotation: _haloCtrl.value * 2 * math.pi,
                            pulse: _pulseCtrl.value,
                            primaryAccent: primaryAccent,
                            secondaryAccent: secondaryAccent,
                            showRunningOrbits: mode == DoorDockMode.scan,
                          ),
                        ),
                      ),

                      // Inner Sapphire-Glass Dark Core (fills bezel cleanly when static orbits are off)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        width: mode == DoorDockMode.scan ? 46 : 60,
                        height: mode == DoorDockMode.scan ? 46 : 60,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const RadialGradient(
                            center: Alignment(-0.15, -0.62),
                            radius: 1.05,
                            colors: [
                              Color(0xFF2E384A),
                              Color(0xFF151A25),
                              Color(0xFF080B11),
                            ],
                            stops: [0.0, 0.52, 1.0],
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.24),
                            width: 0.9,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.52),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Subtle curved sapphire-crystal top-rim reflection
                            Positioned(
                              top: 2.5,
                              child: Container(
                                width: 26,
                                height: 10,
                                decoration: BoxDecoration(
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(18),
                                    bottom: Radius.circular(6),
                                  ),
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.white.withValues(alpha: 0.22),
                                      Colors.white.withValues(alpha: 0.0),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ShaderMask(
                                  shaderCallback: (bounds) => LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.white,
                                      coreIconTint,
                                    ],
                                  ).createShader(bounds),
                                  child: Icon(
                                    coreIcon,
                                    color: Colors.white,
                                    size: mode == DoorDockMode.scan ? 19 : 21,
                                  ),
                                ),
                                SizedBox(
                                  height: mode == DoorDockMode.scan ? 1 : 2,
                                ),
                                Text(
                                  coreLabel,
                                  style: TextStyle(
                                    color: isWalkOut
                                        ? const Color(0xFFFDE68A)
                                        : (mode == DoorDockMode.scan
                                            ? const Color(0xB8E2E8F0)
                                            : primaryAccent.withValues(
                                                alpha: 0.92,
                                              )),
                                    fontSize: isWalkOut
                                        ? 6.4
                                        : (mode == DoorDockMode.scan
                                            ? 6.8
                                            : 7.0),
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: isWalkOut
                                        ? 0.75
                                        : (mode == DoorDockMode.scan
                                            ? 1.25
                                            : 1.0),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WingTabItem extends StatelessWidget {
  const _WingTabItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              selected ? activeIcon : icon,
              size: 21,
              color: selected ? Colors.white : Colors.white38,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? Colors.white : Colors.white54,
              ),
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              width: selected ? 4.5 : 0,
              height: selected ? 4.5 : 0,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF7CEEE2),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: const Color(0xFF7CEEE2).withValues(alpha: 0.95),
                          blurRadius: 7,
                          spreadRadius: 1.5,
                        ),
                      ]
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Paints BOTH the top glowing Cyan-to-Gold arch horizon AND the lower
/// sculpted brushed-titanium dock curving DOWN in a U-cradle under the core.
class _KineticWingPainter extends CustomPainter {
  const _KineticWingPainter({
    required this.glowHeadroom,
    required this.archLift,
    required this.coreCenterY,
    required this.pulse,
    required this.primaryAccent,
    required this.secondaryAccent,
  });

  final double glowHeadroom;
  final double archLift;
  final double coreCenterY;
  final double pulse;
  final Color primaryAccent;
  final Color secondaryAccent;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = coreCenterY;
    final horizonY = glowHeadroom + archLift; // cy - 8.0

    // Base concentric cavity radius around the 72px (R=36) core -> sleek 7px gap
    const double cavityR = 43.0;

    // 1. Top Horizon Beam: tangent-matched circular fillet -> concentric circular arch -> fillet
    const double topFilletR = 24.0;
    final double dyTop = (cy - horizonY) + topFilletR;
    final double sumTop = cavityR + topFilletR;
    final double dxTop = math.sqrt(sumTop * sumTop - dyTop * dyTop);
    final double tTop = cavityR / sumTop;
    final Offset topLeftTan = Offset(cx - dxTop * tTop, cy - dyTop * tTop);
    final Offset topRightTan = Offset(cx + dxTop * tTop, cy - dyTop * tTop);

    final topArchPath = Path()
      ..moveTo(0, horizonY)
      ..lineTo(cx - dxTop, horizonY)
      ..arcToPoint(
        topLeftTan,
        radius: const Radius.circular(topFilletR),
        clockwise: false,
      )
      ..arcToPoint(
        topRightTan,
        radius: const Radius.circular(cavityR),
        clockwise: true,
      )
      ..arcToPoint(
        Offset(cx + dxTop, horizonY),
        radius: const Radius.circular(topFilletR),
        clockwise: false,
      )
      ..lineTo(w, horizonY);

    // Dark obsidian recess fill between the top arch and bottom of screen
    final cavityBackPath = Path.from(topArchPath)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      cavityBackPath,
      Paint()..color = const Color(0xFF0A0D14),
    );

    // Minimal subtle left & right ambient tint
    final leftAura = Paint()
      ..shader = RadialGradient(
        colors: [
          primaryAccent.withValues(alpha: 0.09 + (0.03 * pulse)),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(center: Offset(cx - 24, cy - 10), radius: 52),
      );
    canvas.drawCircle(Offset(cx - 24, cy - 10), 52, leftAura);

    final rightAura = Paint()
      ..shader = RadialGradient(
        colors: [
          secondaryAccent.withValues(alpha: 0.08 + (0.03 * pulse)),
          Colors.transparent,
        ],
      ).createShader(
        Rect.fromCircle(center: Offset(cx + 24, cy - 10), radius: 52),
      );
    canvas.drawCircle(Offset(cx + 24, cy - 10), 52, rightAura);

    // Razor-thin luminous Horizon Hairline
    final double archPeakY = cy - cavityR;
    final beamHaloShader = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        primaryAccent.withValues(alpha: 0.04),
        primaryAccent.withValues(alpha: 0.28),
        primaryAccent.withValues(alpha: 0.42),
        secondaryAccent.withValues(alpha: 0.42),
        secondaryAccent.withValues(alpha: 0.28),
        secondaryAccent.withValues(alpha: 0.04),
      ],
      stops: const [0.0, 0.24, 0.45, 0.55, 0.76, 1.0],
    ).createShader(Rect.fromLTWH(0, archPeakY, w, horizonY - archPeakY + 4));

    final beamCoreShader = LinearGradient(
      begin: Alignment.centerLeft,
      end: Alignment.centerRight,
      colors: [
        primaryAccent.withValues(alpha: 0.10),
        primaryAccent.withValues(alpha: 0.72),
        primaryAccent.withValues(alpha: 0.95),
        secondaryAccent.withValues(alpha: 0.95),
        secondaryAccent.withValues(alpha: 0.72),
        secondaryAccent.withValues(alpha: 0.10),
      ],
      stops: const [0.0, 0.22, 0.45, 0.55, 0.78, 1.0],
    ).createShader(Rect.fromLTWH(0, archPeakY, w, horizonY - archPeakY + 4));

    canvas.drawPath(
      topArchPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..shader = beamHaloShader
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );
    canvas.drawPath(
      topArchPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..shader = beamCoreShader,
    );

    // 2. Lower Brushed-Titanium Dock: tangent-matched rounded shoulders -> concentric circular U-cradle
    final double dockTopY = horizonY + 4.5; // tight sleek 4.5px channel below colored horizon line
    const double shoulderR = 22.0;
    final double dyBot = (dockTopY + shoulderR) - cy;
    final double sumBot = cavityR + shoulderR;
    final double dxBot = math.sqrt(sumBot * sumBot - dyBot * dyBot);
    final double tBot = cavityR / sumBot;
    final Offset botLeftTan = Offset(cx - dxBot * tBot, cy + dyBot * tBot);
    final Offset botRightTan = Offset(cx + dxBot * tBot, cy + dyBot * tBot);

    final lowerCradleTop = Path()
      ..moveTo(0, dockTopY)
      ..lineTo(cx - dxBot, dockTopY)
      ..arcToPoint(
        botLeftTan,
        radius: const Radius.circular(shoulderR),
        clockwise: true,
      )
      ..arcToPoint(
        botRightTan,
        radius: const Radius.circular(cavityR),
        clockwise: false,
      )
      ..arcToPoint(
        Offset(cx + dxBot, dockTopY),
        radius: const Radius.circular(shoulderR),
        clockwise: true,
      )
      ..lineTo(w, dockTopY);

    final lowerDockFill = Path.from(lowerCradleTop)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();

    canvas.drawPath(
      lowerDockFill,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF1A202C),
            Color(0xFF121620),
            Color(0xFF0C0F16),
          ],
        ).createShader(Rect.fromLTWH(0, dockTopY, w, h - dockTopY)),
    );

    // Subtle crisp brushed-metal rim along the lower U-cradle
    final double cradleBottomY = cy + cavityR;
    canvas.drawPath(
      lowerCradleTop,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0x22FFFFFF),
            Color(0x3CA5F3FC),
            Color(0x1EFFFFFF),
            Color(0x3CFDE68A),
            Color(0x22FFFFFF),
          ],
          stops: [0.0, 0.30, 0.50, 0.70, 1.0],
        ).createShader(Rect.fromLTWH(0, dockTopY, w, cradleBottomY - dockTopY)),
    );
  }

  @override
  bool shouldRepaint(covariant _KineticWingPainter oldDelegate) =>
      oldDelegate.pulse != pulse ||
      oldDelegate.glowHeadroom != glowHeadroom ||
      oldDelegate.archLift != archLift ||
      oldDelegate.coreCenterY != coreCenterY ||
      oldDelegate.primaryAccent != primaryAccent ||
      oldDelegate.secondaryAccent != secondaryAccent;
}

/// Paints a luxury Swiss-chronograph / VisionOS machined bezel around the center core:
/// - CNC brushed-titanium conic chamfer bezel catching directional highlights
/// - Recessed obsidian orbital channel
/// - Outer clockwise comet-tail arcs with bright tips
/// - Inner counter-rotating delicate shimmer slivers for living kinetic depth
class _SciFiCorePainter extends CustomPainter {
  const _SciFiCorePainter({
    required this.rotation,
    required this.pulse,
    required this.primaryAccent,
    required this.secondaryAccent,
    this.showRunningOrbits = true,
  });

  final double rotation;
  final double pulse;
  final Color primaryAccent;
  final Color secondaryAccent;
  final bool showRunningOrbits;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width / 2 - 1.5; // 34.5
    final orbitR = outerR - 4.2; // 30.3
    final innerOrbitR = outerR - 7.8; // 26.7
    final outerRect = Rect.fromCircle(center: center, radius: outerR);
    final orbitRect = Rect.fromCircle(center: center, radius: orbitR);
    final innerOrbitRect = Rect.fromCircle(center: center, radius: innerOrbitR);

    // 1. Recessed obsidian orbital track background
    canvas.drawCircle(
      center,
      outerR - 0.8,
      Paint()..color = const Color(0xFF0C1018),
    );

    // 2. Machined conic brushed-titanium chamfer bezel (3D metallic reflection)
    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..shader = SweepGradient(
          colors: [
            secondaryAccent.withValues(alpha: 0.42),
            const Color(0x1CFFFFFF),
            const Color(0x2A334155),
            primaryAccent.withValues(alpha: 0.42),
            const Color(0x44FFFFFF),
            const Color(0x22334155),
            secondaryAccent.withValues(alpha: 0.42),
          ],
          stops: const [0.0, 0.16, 0.34, 0.52, 0.68, 0.84, 1.0],
        ).createShader(outerRect),
    );

    // 3. Subtle recessed inner precision groove
    canvas.drawCircle(
      center,
      innerOrbitR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.75
        ..color = Colors.white.withValues(alpha: 0.10),
    );

    if (!showRunningOrbits) return;

    // 4. Outer clockwise comet-tail orbital arcs
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    canvas.translate(-center.dx, -center.dy);

    const double arcSweep = math.pi * 0.64;
    final arcs = <(double, Color)>[
      (-math.pi * 0.82, primaryAccent),
      (math.pi * 0.18, secondaryAccent),
    ];

    for (final arc in arcs) {
      final startA = arc.$1;
      final color = arc.$2;

      // Tight soft rim glow
      canvas.drawArc(
        orbitRect,
        startA,
        arcSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.4
          ..strokeCap = StrokeCap.round
          ..color = color.withValues(alpha: 0.15 + (0.06 * pulse))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
      );

      // Tapered comet-tail luminous arc
      canvas.drawArc(
        orbitRect,
        startA,
        arcSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            startAngle: 0.0,
            endAngle: arcSweep,
            transform: GradientRotation(startA),
            colors: [
              color.withValues(alpha: 0.03),
              color.withValues(alpha: 0.60),
              color.withValues(alpha: 0.98),
            ],
            stops: const [0.0, 0.65, 1.0],
          ).createShader(orbitRect),
      );

      // Crisp luminous pearl at leading tip
      final tipA = startA + arcSweep;
      final tipPos = Offset(
        center.dx + orbitR * math.cos(tipA),
        center.dy + orbitR * math.sin(tipA),
      );
      canvas.drawCircle(
        tipPos,
        2.1,
        Paint()..color = Colors.white.withValues(alpha: 0.95),
      );
      canvas.drawCircle(
        tipPos,
        3.2,
        Paint()
          ..color = color.withValues(alpha: 0.38)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8),
      );
    }
    canvas.restore();

    // 5. Inner counter-rotating micro-shimmer slivers (luxury chronograph depth)
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-rotation * 1.35);
    canvas.translate(-center.dx, -center.dy);

    const double microSweep = math.pi * 0.28;
    final microArcs = <(double, Color)>[
      (0.4, secondaryAccent.withValues(alpha: 0.60)),
      (math.pi + 0.4, primaryAccent.withValues(alpha: 0.60)),
    ];
    for (final m in microArcs) {
      canvas.drawArc(
        innerOrbitRect,
        m.$1,
        microSweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.95
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            startAngle: 0.0,
            endAngle: microSweep,
            transform: GradientRotation(m.$1),
            colors: [
              m.$2.withValues(alpha: 0.0),
              m.$2,
              m.$2.withValues(alpha: 0.0),
            ],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(innerOrbitRect),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SciFiCorePainter oldDelegate) =>
      oldDelegate.showRunningOrbits != showRunningOrbits ||
      (showRunningOrbits &&
          (oldDelegate.rotation != rotation || oldDelegate.pulse != pulse)) ||
      oldDelegate.primaryAccent != primaryAccent ||
      oldDelegate.secondaryAccent != secondaryAccent;
}
