import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/services/hero_avatar_service.dart';
import '../../../domain/models/gym_member.dart';
import '../../../shared_bloc/smart_gym_state.dart';

/// Matte brushed-metal Champagne-Gold Member Pass card with continuous shimmer
/// flow and a 3D perspective flip animation on tap revealing full plan details.
class FlippingMemberPassCard extends StatefulWidget {
  const FlippingMemberPassCard({
    super.key,
    required this.state,
    required this.onTapRenew,
  });

  final SmartGymState state;
  final VoidCallback onTapRenew;

  @override
  State<FlippingMemberPassCard> createState() => _FlippingMemberPassCardState();
}

class _FlippingMemberPassCardState extends State<FlippingMemberPassCard>
    with TickerProviderStateMixin {
  late final AnimationController _flipCtrl;
  late final AnimationController _shimmerCtrl;
  late final Animation<double> _flipAnim;
  bool _showingBack = false;

  @override
  void initState() {
    super.initState();
    _flipCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 620),
    );
    _flipAnim = CurvedAnimation(
      parent: _flipCtrl,
      curve: Curves.easeInOutQuart,
    );
    _shimmerCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
    )..repeat();
  }

  @override
  void dispose() {
    _flipCtrl.dispose();
    _shimmerCtrl.dispose();
    super.dispose();
  }

  void _toggleFlip() {
    HapticFeedback.mediumImpact();
    if (_showingBack) {
      _flipCtrl.reverse();
    } else {
      _flipCtrl.forward();
    }
    _showingBack = !_showingBack;
  }

  static String _fmtInr(int amount) {
    final s = amount.toString();
    if (s.length <= 3) return '₹$s';
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    return '₹${parts.join(',')},$last3';
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final gym = state.currentGym;
    final member = state.currentMember;
    final daysLeft = member?.daysLeft ?? (state.isMembershipExpired ? 0 : 24);
    final isExpired = daysLeft <= 0 || state.isMembershipExpired;
    final borderAccent = isExpired
        ? AppTheme.danger
        : state.isMembershipFrozen
            ? AppTheme.amber
            : const Color(0xFFD8BE7A);

    final double cardHeight = member?.hasDue == true ? 256 : 232;

    return GestureDetector(
      key: const ValueKey('member_pass_flip_card'),
      onTap: _toggleFlip,
      child: AnimatedBuilder(
        animation: _flipAnim,
        builder: (context, _) {
          final t = _flipAnim.value;
          final angle = t * math.pi;
          final isBack = angle > (math.pi / 2);
          final liftPeak = math.sin(t * math.pi).clamp(0.0, 1.0);
          final scale = 1.0 + (0.032 * liftPeak);
          final glintOpacity = (math.pow(liftPeak, 3) * 0.24).toDouble();

          final matrix = Matrix4.identity()
            ..setEntry(3, 2, 0.0010)
            ..rotateY(angle);

          return Transform.scale(
            scale: scale,
            child: Transform(
              alignment: Alignment.center,
              transform: matrix,
              child: SizedBox(
                height: cardHeight,
                child: isBack
                    ? Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()..rotateY(math.pi),
                        child: _buildCardShell(
                          borderAccent: borderAccent,
                          isExpired: isExpired,
                          glintOpacity: glintOpacity,
                          child: _buildBackContent(
                            gymName: gym.name,
                            headTrainer: gym.headTrainer,
                            member: member,
                            daysLeft: daysLeft,
                            isExpired: isExpired,
                            isFrozen: state.isMembershipFrozen,
                          ),
                        ),
                      )
                    : _buildCardShell(
                        borderAccent: borderAccent,
                        isExpired: isExpired,
                        glintOpacity: glintOpacity,
                        child: _buildFrontContent(
                          headTrainer: gym.headTrainer,
                          member: member,
                          daysLeft: daysLeft,
                          isExpired: isExpired,
                          isFrozen: state.isMembershipFrozen,
                        ),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCardShell({
    required Color borderAccent,
    required bool isExpired,
    required double glintOpacity,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            borderAccent.withValues(alpha: 0.78),
            borderAccent.withValues(alpha: 0.22),
            borderAccent.withValues(alpha: 0.55),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: borderAccent.withValues(alpha: 0.14),
            blurRadius: 26,
            offset: const Offset(0, 10),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.65),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      padding: const EdgeInsets.all(1.3),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22.7),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF1D2028),
                Color(0xFF12151C),
                Color(0xFF0B0D13),
              ],
            ),
          ),
          child: Stack(
            children: [
              // Subtle radial warm gold ambient aura behind the card
              Positioned(
                top: -40,
                right: -24,
                child: IgnorePointer(
                  child: Container(
                    width: 190,
                    height: 190,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          borderAccent.withValues(alpha: 0.16),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              child,
              // Continuous metallic shimmer sweep
              if (!isExpired)
                Positioned.fill(
                  child: IgnorePointer(
                    child: AnimatedBuilder(
                      animation: _shimmerCtrl,
                      builder: (_, _) {
                        final sweep = (_shimmerCtrl.value * 3.0) - 1.0;
                        return Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(sweep - 0.55, -0.8),
                              end: Alignment(sweep + 0.55, 0.8),
                              colors: [
                                Colors.transparent,
                                borderAccent.withValues(alpha: 0.08),
                                Colors.white.withValues(alpha: 0.07),
                                Colors.transparent,
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              // Specular glint flash during 3D flip midpoint
              if (glintOpacity > 0.01)
                Positioned.fill(
                  child: IgnorePointer(
                    child: Container(
                      color: Colors.white.withValues(alpha: glintOpacity),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFrontContent({
    required String headTrainer,
    required GymMember? member,
    required int daysLeft,
    required bool isExpired,
    required bool isFrozen,
  }) {
    final memberName = member != null && member.respectfulName.isNotEmpty
        ? member.respectfulName
        : 'Club Member';
    final expiryDate = member?.expiryDate ?? '30d validity';
    const goldText = Color(0xFFE0C684);
    final badgeColor = isExpired
        ? AppTheme.danger
        : isFrozen
            ? AppTheme.amber
            : goldText;

    final totalVisits = member != null
        ? member.totalVisits
        : widget.state.streakDays;
    final visitsLabel =
        '$totalVisits ${totalVisits == 1 ? 'day' : 'days'}';
    final rawWeight = member?.currentWeightKg ?? 0;
    final weightLabel = rawWeight <= 0
        ? '—'
        : (rawWeight % 1 == 0
            ? '${rawWeight.round()} kg'
            : '${rawWeight.toStringAsFixed(1)} kg');

    return Stack(
      children: [
        // Full-height right-aligned Hero Avatar smoothly faded into the card
        Positioned(
          right: 4,
          top: 8,
          bottom: 0,
          child: IgnorePointer(
            child: ShaderMask(
              shaderCallback: (rect) => const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  Colors.transparent,
                  Colors.white,
                  Colors.white,
                ],
                stops: [0.0, 0.24, 1.0],
              ).createShader(rect),
              blendMode: BlendMode.dstIn,
              child: const Hero(
                tag: 'power_hero_avatar',
                child: HeroAvatarImage(
                  width: 146,
                  height: 218,
                ),
              ),
            ),
          ),
        ),

        // Left-side equally spaced column: Pass -> Name -> Weight -> Validity -> Streak -> Days Left
        Padding(
          padding: const EdgeInsets.fromLTRB(15, 18, 146, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // 1. Pass tier
              Text(
                member?.isPtClient == true ? 'VIP • PT PASS' : 'CLUB PASS',
                style: TextStyle(
                  color: isExpired ? AppTheme.danger : goldText,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),

              // 2. Name
              Text(
                memberName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                  height: 1.05,
                ),
              ),

              // 3. Weight
              _FrontMetaLine(label: 'Weight', value: weightLabel),

              // 4. Validity
              _FrontMetaLine(label: 'Valid Till', value: expiryDate),

              // 5. Trained days (actual days attended)
              _FrontMetaLine(
                label: 'Trained',
                value: visitsLabel,
                valueColor: AppTheme.trainerCyan,
              ),

              // 6. Days Left pill
              GestureDetector(
                onTap: (isExpired || (!isFrozen && daysLeft <= 5))
                    ? widget.onTapRenew
                    : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4.5,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.38),
                    ),
                  ),
                  child: Text(
                    isExpired
                        ? 'EXPIRED • RENEW'
                        : isFrozen
                            ? 'FROZEN'
                            : '$daysLeft DAYS LEFT',
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.7,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBackContent({
    required String gymName,
    required String headTrainer,
    required GymMember? member,
    required int daysLeft,
    required bool isExpired,
    required bool isFrozen,
  }) {
    const goldText = Color(0xFFE0C684);
    final planTitle = member?.planTitle ?? '1-Month Regular';
    final joinedDate = member?.joinedDate ?? '—';
    final expiryDate = member?.expiryDate ?? '30d validity';
    final coachName = member?.assignedTrainer?.isNotEmpty == true
        ? member!.assignedTrainer!
        : headTrainer;
    final hasItemizedPt =
        member != null && member.isPtClient && member.ptFeePaid > 0;
    final feeText = member == null
        ? '—'
        : hasItemizedPt
            ? '${_fmtInr(member.feePaid)} (Gym ${_fmtInr((member.feePaid - member.ptFeePaid).clamp(0, member.feePaid))} + PT ${_fmtInr(member.ptFeePaid)})'
            : _fmtInr(member.feePaid);
    final statusText = isExpired
        ? 'Expired'
        : isFrozen
            ? 'Frozen'
            : 'Active • ${daysLeft}d left';
    final statusColor = isExpired
        ? AppTheme.danger
        : isFrozen
            ? AppTheme.amber
            : AppTheme.trainerCyan;

    return Padding(
      key: const ValueKey('member_pass_back_side'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'PLAN DETAILS',
                style: TextStyle(
                  color: goldText,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  gymName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: Colors.white38,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.flip_rounded,
                size: 15,
                color: Colors.white.withValues(alpha: 0.3),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.08)),
          const SizedBox(height: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _BackGridCell(
                        label: 'Plan',
                        value: planTitle,
                        valueColor: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _BackGridCell(
                        label: 'Status',
                        value: statusText,
                        valueColor: statusColor,
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: _BackGridCell(
                        label: 'Joined',
                        value: joinedDate,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _BackGridCell(
                        label: 'Valid Till',
                        value: expiryDate,
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: _BackGridCell(
                        label: 'Coach',
                        value: coachName,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _BackGridCell(
                        label: 'Payment Mode',
                        value: member?.paymentMode.isNotEmpty == true
                            ? member!.paymentMode
                            : '—',
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
                _BackDetailRow(
                  label: 'Fee Paid',
                  value: feeText,
                  valueColor: Colors.white,
                ),
                if (member?.hasDue == true)
                  _BackDetailRow(
                    label: 'Balance Due',
                    value: _fmtInr(member!.dueAmount),
                    valueColor: AppTheme.amber,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FrontMetaLine extends StatelessWidget {
  const _FrontMetaLine({
    required this.label,
    required this.value,
    this.valueColor = Colors.white,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white38,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: valueColor,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _BackGridCell extends StatelessWidget {
  const _BackGridCell({
    required this.label,
    required this.value,
    this.valueColor = Colors.white70,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final Color valueColor;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white38,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: valueColor,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _BackDetailRow extends StatelessWidget {
  const _BackDetailRow({
    required this.label,
    required this.value,
    this.valueColor = Colors.white70,
  });

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white38,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}
