import 'dart:convert';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/cred_neopop_widgets.dart';
import '../../../domain/models/gym_announcement.dart';
import '../../../domain/models/gym_class.dart';
import '../../../domain/models/gym_member.dart';
import '../../../shared_bloc/smart_gym_bloc.dart';
import '../../../shared_bloc/smart_gym_event.dart';
import '../../../shared_bloc/smart_gym_state.dart';

String _normPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.length > 10) return digits.substring(digits.length - 10);
  return digits;
}

String _effectiveMemberId(GymMember? member, String authPhone) {
  if (member?.id.trim().isNotEmpty == true) return member!.id.trim();
  final p = _normPhone(authPhone);
  if (p.isNotEmpty) return 'mem_$p';
  return 'local_member';
}

ClassEnrollment? _findMyEnrollment(
  GymClass cls,
  GymMember? member,
  String authPhone,
) {
  final myId = _effectiveMemberId(member, authPhone);
  final myPhone = _normPhone(
    (member?.phone.isNotEmpty == true ? member!.phone : authPhone),
  );
  for (final e in cls.enrollments) {
    if (e.memberId == myId) return e;
    if (myPhone.isNotEmpty && _normPhone(e.memberPhone) == myPhone) return e;
  }
  return null;
}

Uint8List? _tryDecodeBase64(String raw) {
  if (raw.trim().isEmpty) return null;
  try {
    return base64Decode(raw.trim());
  } catch (_) {
    return null;
  }
}

void showPaymentProofViewer(
  BuildContext context, {
  required String title,
  required String base64Image,
}) {
  final bytes = _tryDecodeBase64(base64Image);
  if (bytes == null) return;
  showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.9),
    builder: (ctx) => Dialog(
      backgroundColor: const Color(0xFF121620),
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: AppTheme.trainerCyan.withValues(alpha: 0.3)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.receipt_long_rounded,
                  color: AppTheme.trainerCyan,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                ),
              ],
            ),
          ),
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(22),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.68,
              ),
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Option 1 — Compact glowing Champagne-Gold / Cyan Story Ring for the
/// top-right action slot of [CustomerAppRoot]'s App Bar.
/// Tracks viewed story IDs persistently per gym:
/// - Shows the **unseen count** (`3` -> `2` -> `1`) as the member views stories.
/// - Once all active offers are viewed, hides the number badge completely and
///   switches to a calm subtle titanium ring (still tappable anytime to rewatch).
/// - Starts playback at the first unseen story when tapped.
class CustomerOffersAppBarRing extends StatefulWidget {
  const CustomerOffersAppBarRing({super.key, required this.state});

  final SmartGymState state;

  @override
  State<CustomerOffersAppBarRing> createState() =>
      _CustomerOffersAppBarRingState();
}

class _CustomerOffersAppBarRingState extends State<CustomerOffersAppBarRing> {
  Set<String> _seenIds = <String>{};
  String _loadedGymId = '';

  String _prefsKey(String gymId) => 'customer_seen_announcements_$gymId';

  @override
  void initState() {
    super.initState();
    _loadSeenForGym(widget.state.currentGym.id);
  }

  @override
  void didUpdateWidget(covariant CustomerOffersAppBarRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    final gymId = widget.state.currentGym.id;
    if (gymId != _loadedGymId) {
      _loadSeenForGym(gymId);
    }
  }

  Future<void> _loadSeenForGym(String gymId) async {
    if (gymId.isEmpty) return;
    _loadedGymId = gymId;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_prefsKey(gymId)) ?? const <String>[];
      if (!mounted || _loadedGymId != gymId) return;
      setState(() => _seenIds = saved.toSet());
    } catch (_) {}
  }

  Future<void> _markSeen(String announcementId) async {
    if (announcementId.isEmpty || _seenIds.contains(announcementId)) return;
    final next = <String>{..._seenIds, announcementId};
    if (mounted) {
      setState(() => _seenIds = next);
    }
    final gymId = widget.state.currentGym.id;
    if (gymId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_prefsKey(gymId), next.toList());
    } catch (_) {}
  }

  Color _ringAccent(String tag) {
    switch (tag.toLowerCase()) {
      case 'offer':
        return const Color(0xFFE5C158);
      case 'event':
        return const Color(0xFF5EEAD4);
      case 'notice':
        return const Color(0xFF94A3B8);
      default:
        return const Color(0xFF7CEEE2);
    }
  }

  IconData _tagIcon(String tag) {
    switch (tag.toLowerCase()) {
      case 'offer':
        return Icons.local_offer_rounded;
      case 'event':
        return Icons.bolt_rounded;
      case 'notice':
        return Icons.campaign_rounded;
      default:
        return Icons.auto_awesome_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.state.announcements.where((a) => a.isActive).toList();
    if (active.isEmpty) return const SizedBox.shrink();

    final unseenList = active.where((a) => !_seenIds.contains(a.id)).toList();
    final unseenCount = unseenList.length;
    final hasUnseen = unseenCount > 0;
    final lead = hasUnseen ? unseenList.first : active.first;
    final startIdx = hasUnseen ? active.indexOf(unseenList.first) : 0;

    final bytes = _tryDecodeBase64(lead.imageBase64);
    final accent = _ringAccent(lead.tag);
    final isOffer = lead.tag.toLowerCase() == 'offer';

    return GestureDetector(
      key: const ValueKey('customer_offers_appbar_ring'),
      onTap: () {
        HapticFeedback.selectionClick();
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          sheetAnimationStyle: const AnimationStyle(
            duration: Duration(milliseconds: 340),
            reverseDuration: Duration(milliseconds: 220),
            curve: Curves.easeOutExpo,
          ),
          builder: (_) => _ClubStoriesBottomSheet(
            stories: active,
            initialIndex: startIdx < 0 ? 0 : startIdx,
            gymName: widget.state.currentGym.name,
            onStoryViewed: _markSeen,
          ),
        );
      },
      child: SizedBox(
        width: 46,
        height: 46,
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            // Glowing Gold/Cyan ring when unseen; calm muted titanium ring once all seen
            Container(
              width: 44,
              height: 44,
              padding: const EdgeInsets.all(2.0),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: hasUnseen
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          accent,
                          accent.withValues(alpha: 0.45),
                          isOffer
                              ? const Color(0xFFFDE68A)
                              : const Color(0xFFA5F3FC),
                        ],
                      )
                    : LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(alpha: 0.30),
                          Colors.white.withValues(alpha: 0.12),
                        ],
                      ),
                boxShadow: hasUnseen
                    ? [
                        BoxShadow(
                          color: accent.withValues(alpha: 0.34),
                          blurRadius: 12,
                        ),
                      ]
                    : null,
              ),
              child: Container(
                padding: const EdgeInsets.all(2.0),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF07090D),
                ),
                child: ClipOval(
                  child: bytes != null
                      ? Image.memory(
                          bytes,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                        )
                      : Container(
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              colors: [
                                accent.withValues(alpha: 0.28),
                                const Color(0xFF121622),
                              ],
                            ),
                          ),
                          child: Icon(
                            _tagIcon(lead.tag),
                            color: hasUnseen ? accent : Colors.white54,
                            size: 18,
                          ),
                        ),
                ),
              ),
            ),
            // Unseen count micro-badge — decreases as viewed & disappears at 0
            if (hasUnseen)
              Positioned(
                right: -2,
                bottom: -1,
                child: Container(
                  key: const ValueKey('customer_offers_unseen_badge'),
                  constraints: const BoxConstraints(
                    minWidth: 18,
                    minHeight: 18,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE0C684),
                    shape: unseenCount > 9
                        ? BoxShape.rectangle
                        : BoxShape.circle,
                    borderRadius:
                        unseenCount > 9 ? BorderRadius.circular(99) : null,
                    border: Border.all(
                      color: const Color(0xFF07090D),
                      width: 1.6,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$unseenCount',
                    style: const TextStyle(
                      color: Color(0xFF0A0D14),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      height: 1.0,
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

/// Premium full-width edge-to-edge Bottom Sheet Story Viewer (zero outer side
/// gaps) with Instagram-style animated top progress bars, hold-to-pause,
/// tap left/right navigation, and uncropped poster display.
class _ClubStoriesBottomSheet extends StatefulWidget {
  const _ClubStoriesBottomSheet({
    required this.stories,
    required this.initialIndex,
    required this.gymName,
    this.onStoryViewed,
  });

  final List<GymAnnouncement> stories;
  final int initialIndex;
  final String gymName;
  final ValueChanged<String>? onStoryViewed;

  @override
  State<_ClubStoriesBottomSheet> createState() =>
      _ClubStoriesBottomSheetState();
}

class _ClubStoriesBottomSheetState extends State<_ClubStoriesBottomSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressCtrl;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.stories.length - 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onStoryViewed?.call(widget.stories[_index].id);
      }
    });
    _progressCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _advanceNext();
        }
      });
    _progressCtrl.forward();
  }

  void _advanceNext() {
    if (!mounted) return;
    if (_index < widget.stories.length - 1) {
      setState(() => _index++);
      widget.onStoryViewed?.call(widget.stories[_index].id);
      _progressCtrl.forward(from: 0.0);
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  void _goPrev() {
    if (!mounted) return;
    if (_index > 0) {
      setState(() => _index--);
      widget.onStoryViewed?.call(widget.stories[_index].id);
    }
    _progressCtrl.forward(from: 0.0);
  }

  @override
  void dispose() {
    _progressCtrl.dispose();
    super.dispose();
  }

  Color _accentFor(String tag) {
    switch (tag.toLowerCase()) {
      case 'offer':
        return const Color(0xFFE5C158);
      case 'event':
        return const Color(0xFF5EEAD4);
      case 'notice':
        return const Color(0xFF94A3B8);
      default:
        return const Color(0xFF7CEEE2);
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.stories[_index.clamp(0, widget.stories.length - 1)];
    final accent = _accentFor(post.tag);
    final bytes = _tryDecodeBase64(post.imageBase64);
    final hasTitle = post.title.trim().isNotEmpty;
    final hasMsg = post.message.trim().isNotEmpty;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final sheetHeight = bytes != null
        ? MediaQuery.of(context).size.height * 0.76
        : MediaQuery.of(context).size.height * 0.42;

    return GestureDetector(
      onLongPressStart: (_) => _progressCtrl.stop(),
      onLongPressEnd: (_) => _progressCtrl.forward(),
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v < -220) {
          _advanceNext();
        } else if (v > 220) {
          _goPrev();
        }
      },
      onTapUp: (details) {
        final w = MediaQuery.of(context).size.width;
        if (details.globalPosition.dx < w * 0.30) {
          _goPrev();
        } else {
          _advanceNext();
        }
      },
      child: Container(
        width: double.infinity,
        height: sheetHeight,
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          color: Color(0xFF0A0D14),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: Stack(
              key: ValueKey<String>(post.id),
              fit: StackFit.expand,
              children: [
                // 1. Instagram-style ambient blurred backdrop (zero side/top/bottom gaps for ANY aspect ratio)
                if (bytes != null) ...[
                  ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                    child: Transform.scale(
                      scale: 1.15,
                      child: Image.memory(
                        bytes,
                        fit: BoxFit.cover,
                        width: double.infinity,
                        height: double.infinity,
                      ),
                    ),
                  ),
                  Container(
                    color: Colors.black.withValues(alpha: 0.46),
                  ),
                  // 2. Crisp uncropped poster centered cleanly over the ambient backdrop (no scrolling)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      0,
                      26,
                      0,
                      (hasTitle || hasMsg) ? bottomInset + 84 : bottomInset + 12,
                    ),
                    child: Image.memory(
                      bytes,
                      fit: BoxFit.contain,
                      width: double.infinity,
                      height: double.infinity,
                    ),
                  ),
                ] else
                  // Text-only story luxury gradient stage
                  Container(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(0.6, -0.4),
                        radius: 1.3,
                        colors: [
                          accent.withValues(alpha: 0.22),
                          const Color(0xFF0C101A),
                        ],
                      ),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      24,
                      48,
                      24,
                      bottomInset + 28,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (hasTitle)
                          Text(
                            post.title.trim(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                              height: 1.2,
                              letterSpacing: -0.3,
                            ),
                          ),
                        if (hasMsg) ...[
                          if (hasTitle) const SizedBox(height: 10),
                          Text(
                            post.message.trim(),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 15,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                // 3. Top subtle scrim + Instagram-style running progress line floating right at top
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 22),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.65),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: AnimatedBuilder(
                      animation: _progressCtrl,
                      builder: (_, _) => Row(
                        children: List.generate(widget.stories.length, (i) {
                          final double val = i < _index
                              ? 1.0
                              : (i == _index ? _progressCtrl.value : 0.0);
                          return Expanded(
                            child: Container(
                              height: 2.8,
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.28),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: FractionallySizedBox(
                                alignment: Alignment.centerLeft,
                                widthFactor: val,
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        accent,
                                        Colors.white,
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                ),

                // 4. Bottom gradient caption overlay (ONLY if poster + text exists)
                if (bytes != null && (hasTitle || hasMsg))
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: EdgeInsets.fromLTRB(
                        20,
                        32,
                        20,
                        bottomInset + 20,
                      ),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.82),
                            Colors.black.withValues(alpha: 0.94),
                          ],
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (hasTitle)
                            Text(
                              post.title.trim(),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                letterSpacing: -0.2,
                              ),
                            ),
                          if (hasMsg) ...[
                            if (hasTitle) const SizedBox(height: 4),
                            Text(
                              post.message.trim(),
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                height: 1.4,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sleek CRED-dark Group Classes & Workshops section on Club Pass.
/// Renders nothing when the gym has not added any classes (zero clutter).
class CustomerGroupClassesSection extends StatelessWidget {
  const CustomerGroupClassesSection({super.key, required this.state});

  final SmartGymState state;

  @override
  Widget build(BuildContext context) {
    final classes = state.gymClasses;
    if (classes.isEmpty) return const SizedBox.shrink();

    final member = state.currentMember;

    return Column(
      key: const ValueKey('customer_group_classes_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Row(
          children: [
            const Expanded(
              child: Text(
                'GROUP CLASSES',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                ),
              ),
            ),
            Text(
              '${classes.length} AVAILABLE',
              style: const TextStyle(
                color: AppTheme.trainerCyan,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 164,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: classes.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, idx) {
              final cls = classes[idx];
              final myBooking = _findMyEnrollment(
                cls,
                member,
                state.authenticatedPhone,
              );
              final isEnrolled = myBooking != null;
              final isConfirmed = myBooking?.isConfirmed == true;
              final isPending = myBooking?.isPending == true;
              final accent =
                  cls.isPaid ? AppTheme.ownerGold : AppTheme.trainerCyan;

              return SizedBox(
                width: classes.length == 1
                    ? MediaQuery.of(context).size.width - 40
                    : 274,
                child: CredMetalCard(
                  glowColor: isConfirmed
                      ? AppTheme.trainerCyan
                      : isPending
                          ? AppTheme.amber
                          : accent,
                  borderRadius: 20,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: accent.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              cls.topic.toUpperCase(),
                              style: TextStyle(
                                color: accent,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            cls.priceSummary,
                            style: TextStyle(
                              color: cls.isPaid
                                  ? AppTheme.ownerGold
                                  : AppTheme.trainerCyan,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const Spacer(),
                          if (cls.hasSpotLimit)
                            Text(
                              cls.isFull
                                  ? 'FULL'
                                  : '${cls.spotsRemaining} LEFT',
                              style: TextStyle(
                                color: cls.isFull
                                    ? AppTheme.danger
                                    : Colors.white54,
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        cls.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 13,
                            color: Colors.white54,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              '${cls.scheduleSummary}${cls.coachName.isNotEmpty ? ' • ${cls.coachName}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          if (isEnrolled && isConfirmed) ...[
                            Container(
                              key: ValueKey('customer_class_enrolled_${cls.id}'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.trainerCyan
                                    .withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: AppTheme.trainerCyan
                                      .withValues(alpha: 0.5),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.verified_rounded,
                                    size: 13.5,
                                    color: AppTheme.trainerCyan,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'ENROLLED',
                                    style: TextStyle(
                                      color: AppTheme.trainerCyan,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (myBooking.hasPaymentProof) ...[
                              const Spacer(),
                              TextButton(
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(0, 28),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () => showPaymentProofViewer(
                                  context,
                                  title: '${cls.title} • Receipt',
                                  base64Image: myBooking.paymentProofBase64,
                                ),
                                child: const Text(
                                  'Receipt ›',
                                  style: TextStyle(
                                    color: AppTheme.ownerGold,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ] else if (isEnrolled && isPending) ...[
                            Flexible(
                              child: Container(
                                key: ValueKey(
                                  'customer_class_pending_${cls.id}',
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.amber.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color:
                                        AppTheme.amber.withValues(alpha: 0.5),
                                  ),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.hourglass_top_rounded,
                                      size: 13,
                                      color: AppTheme.amber,
                                    ),
                                    SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        'RESERVED • PAY AT DESK',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: AppTheme.amber,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.4,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ] else if (cls.isFull) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: const Text(
                                'BATCH FULL',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ] else ...[
                            Expanded(
                              child: SizedBox(
                                height: 36,
                                child: FilledButton(
                                  key: ValueKey(
                                    'customer_class_book_${cls.id}',
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: accent,
                                    foregroundColor: Colors.black,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: () {
                                    HapticFeedback.mediumImpact();
                                    final myId = _effectiveMemberId(
                                      member,
                                      state.authenticatedPhone,
                                    );
                                    final myName =
                                        member?.name.isNotEmpty == true
                                            ? member!.name
                                            : 'Club Member';
                                    final myPhone =
                                        member?.phone.isNotEmpty == true
                                            ? member!.phone
                                            : state.authenticatedPhone;

                                    final enrollment = ClassEnrollment(
                                      memberId: myId,
                                      memberName: myName,
                                      memberPhone: myPhone,
                                      status:
                                          cls.isPaid ? 'pending' : 'confirmed',
                                      paidAmountInr: 0,
                                      paymentMode:
                                          cls.isPaid ? 'Cash' : 'Included',
                                      enrolledAtMs:
                                          DateTime.now().millisecondsSinceEpoch,
                                    );
                                    context.read<SmartGymBloc>().add(
                                          EnrollMemberInClassEvent(
                                            classId: cls.id,
                                            enrollment: enrollment,
                                          ),
                                        );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        backgroundColor: accent,
                                        content: Text(
                                          cls.isPaid
                                              ? 'Spot reserved in ${cls.title}! Pay ₹${cls.priceInr} at the gym desk to confirm.'
                                              : 'Booked into ${cls.title}! See you on the floor.',
                                          style: const TextStyle(
                                            color: Colors.black,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                  child: Text(
                                    cls.isPaid
                                        ? 'RESERVE • ₹${cls.priceInr}'
                                        : 'BOOK FREE SPOT',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Opens a clean, full-screen Apple Wallet / CRED-style Receipts page showing
/// itemized Membership + PT breakdown, payment proof viewer, and Group Class receipts.
void showCustomerPaymentsSheet(BuildContext context, SmartGymState state) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _CustomerReceiptsScreen(state: state),
    ),
  );
}

class _CustomerReceiptsScreen extends StatelessWidget {
  const _CustomerReceiptsScreen({required this.state});

  final SmartGymState state;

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
    final gym = state.currentGym;
    final member = state.currentMember;
    final paidClasses = <(GymClass, ClassEnrollment)>[];
    for (final cls in state.gymClasses) {
      final e = _findMyEnrollment(cls, member, state.authenticatedPhone);
      if (e != null && (cls.isPaid || e.paidAmountInr > 0 || e.hasPaymentProof)) {
        paidClasses.add((cls, e));
      }
    }

    final hasItemizedPt =
        member != null && member.isPtClient && member.ptFeePaid > 0;
    final baseMembershipFee = member == null
        ? 0
        : (hasItemizedPt
            ? (member.feePaid - member.ptFeePaid).clamp(0, member.feePaid)
            : member.feePaid);
    final proofBytes =
        member != null ? _tryDecodeBase64(member.paymentProofBase64) : null;

    return Scaffold(
      key: const ValueKey('customer_payments_sheet'),
      backgroundColor: AppTheme.scaffoldBg,
      appBar: AppBar(
        backgroundColor: AppTheme.scaffoldBg,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Receipts',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
        children: [
          if (member != null) ...[
            // Official Unified Membership & PT Receipt Card
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF131722),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Receipt Summary Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                gym.name.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.3,
                                ),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  member.hasDue
                                      ? Icons.schedule_rounded
                                      : Icons.check_circle_rounded,
                                  size: 14,
                                  color: member.hasDue
                                      ? AppTheme.amber
                                      : AppTheme.trainerCyan,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  member.hasDue
                                      ? 'Due ${_fmtInr(member.dueAmount)}'
                                      : 'Paid',
                                  style: TextStyle(
                                    color: member.hasDue
                                        ? AppTheme.amber
                                        : AppTheme.trainerCyan,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _fmtInr(member.feePaid),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.8,
                            height: 1.05,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Paid via ${member.paymentMode} • ${member.joinedDate}',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),

                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),

                  // Itemized Line Items
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    child: Column(
                      children: [
                        _InvoiceLineItem(
                          label: 'Gym Membership',
                          sublabel: member.planTitle,
                          amount: _fmtInr(baseMembershipFee),
                        ),
                        if (hasItemizedPt) ...[
                          const SizedBox(height: 14),
                          _InvoiceLineItem(
                            label: 'Personal Training',
                            sublabel: member.assignedTrainer?.isNotEmpty == true
                                ? 'Coach ${member.assignedTrainer}'
                                : 'PT Add-On',
                            amount: _fmtInr(member.ptFeePaid),
                          ),
                        ] else if (member.isPtClient &&
                            member.assignedTrainer?.isNotEmpty == true) ...[
                          const SizedBox(height: 14),
                          _InvoiceLineItem(
                            label: 'Personal Trainer',
                            sublabel: 'Included in plan',
                            amount: member.assignedTrainer!,
                            isMetaValue: true,
                          ),
                        ],
                        if (member.hasDue) ...[
                          const SizedBox(height: 14),
                          _InvoiceLineItem(
                            label: 'Balance Due',
                            sublabel: 'Payable at front desk',
                            amount: _fmtInr(member.dueAmount),
                            valueColor: AppTheme.amber,
                          ),
                        ],
                      ],
                    ),
                  ),

                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.08),
                  ),

                  // Metadata Footer
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                    child: Column(
                      children: [
                        _InvoiceMetaRow(
                          label: 'Valid Till',
                          value: member.expiryDate,
                        ),
                        const SizedBox(height: 8),
                        _InvoiceMetaRow(
                          label: 'Payment Mode',
                          value: member.paymentReference.isNotEmpty
                              ? '${member.paymentMode} • ${member.paymentReference}'
                              : member.paymentMode,
                        ),
                      ],
                    ),
                  ),

                  // Payment Proof Screenshot Row (when attached)
                  if (proofBytes != null) ...[
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(22),
                        ),
                        onTap: () {
                          HapticFeedback.selectionClick();
                          showPaymentProofViewer(
                            context,
                            title: '${member.planTitle} • Receipt',
                            base64Image: member.paymentProofBase64,
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 16, 12),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.memory(
                                  proofBytes,
                                  width: 38,
                                  height: 38,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Payment Screenshot',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    SizedBox(height: 1),
                                    Text(
                                      'Verified attachment • Tap to view',
                                      style: TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: Colors.white38,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ] else
            Container(
              padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
              decoration: BoxDecoration(
                color: const Color(0xFF131722),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    color: Colors.white38,
                    size: 32,
                  ),
                  SizedBox(height: 10),
                  Text(
                    'No receipts yet',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),

          // Paid Group Classes Section (Single Grouped Card)
          if (paidClasses.isNotEmpty) ...[
            const SizedBox(height: 26),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 10),
              child: Text(
                'GROUP CLASSES & WORKSHOPS',
                style: TextStyle(
                  color: Colors.white38,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF131722),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              child: Column(
                children: List.generate(paidClasses.length, (i) {
                  final cls = paidClasses[i].$1;
                  final enr = paidClasses[i].$2;
                  final isLast = i == paidClasses.length - 1;
                  final paid = enr.isConfirmed;
                  final amt = enr.paidAmountInr > 0
                      ? enr.paidAmountInr
                      : cls.priceInr;

                  return Column(
                    children: [
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.vertical(
                            top: i == 0
                                ? const Radius.circular(20)
                                : Radius.zero,
                            bottom: isLast
                                ? const Radius.circular(20)
                                : Radius.zero,
                          ),
                          onTap: enr.hasPaymentProof
                              ? () => showPaymentProofViewer(
                                    context,
                                    title: '${cls.title} • Receipt',
                                    base64Image: enr.paymentProofBase64,
                                  )
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        cls.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${cls.topic} • ${cls.scheduleSummary}'
                                        '${enr.hasPaymentProof ? ' • Tap for proof' : ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      _fmtInr(amt),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      paid ? 'Paid' : 'Pay at desk',
                                      style: TextStyle(
                                        color: paid
                                            ? AppTheme.trainerCyan
                                            : AppTheme.amber,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (!isLast)
                        Divider(
                          height: 1,
                          indent: 18,
                          endIndent: 18,
                          color: Colors.white.withValues(alpha: 0.07),
                        ),
                    ],
                  );
                }),
              ),
            ),
          ],

          const SizedBox(height: 22),
          const Text(
            'Receipts are verified and updated by your gym front desk.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white38,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceLineItem extends StatelessWidget {
  const _InvoiceLineItem({
    required this.label,
    required this.sublabel,
    required this.amount,
    this.valueColor = Colors.white,
    this.isMetaValue = false,
  });

  final String label;
  final String sublabel;
  final String amount;
  final Color valueColor;
  final bool isMetaValue;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sublabel,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Text(
          amount,
          style: TextStyle(
            color: valueColor,
            fontSize: isMetaValue ? 13 : 14.5,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _InvoiceMetaRow extends StatelessWidget {
  const _InvoiceMetaRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white54,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
