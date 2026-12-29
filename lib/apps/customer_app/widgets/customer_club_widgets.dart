import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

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

/// Sleek CRED-dark horizontal carousel of active gym offers, posters, and updates.
/// Renders nothing when no active announcements exist (zero clutter).
class CustomerAnnouncementsCarousel extends StatelessWidget {
  const CustomerAnnouncementsCarousel({super.key, required this.state});

  final SmartGymState state;

  @override
  Widget build(BuildContext context) {
    final active = state.announcements.where((a) => a.isActive).toList();
    if (active.isEmpty) return const SizedBox.shrink();

    return Column(
      key: const ValueKey('customer_announcements_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.ownerGold,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.ownerGold.withValues(alpha: 0.7),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 7),
            const Expanded(
              child: Text(
                'GYM OFFERS & UPDATES',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                ),
              ),
            ),
            Text(
              '${active.length} ACTIVE',
              style: const TextStyle(
                color: AppTheme.ownerGold,
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 158,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: active.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, idx) {
              final post = active[idx];
              final bytes = _tryDecodeBase64(post.imageBase64);
              final isOffer = post.tag.toLowerCase() == 'offer';
              final accent = isOffer ? AppTheme.ownerGold : AppTheme.trainerCyan;

              return GestureDetector(
                key: ValueKey('customer_announcement_card_${post.id}'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  _showAnnouncementDetailSheet(context, post, state);
                },
                child: Container(
                  width: active.length == 1
                      ? MediaQuery.of(context).size.width - 40
                      : 284,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF1C2232), Color(0xFF10141F)],
                    ),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.35),
                      width: 1.1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.12),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (bytes != null) ...[
                        Image.memory(bytes, fit: BoxFit.cover),
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.25),
                                Colors.black.withValues(alpha: 0.86),
                              ],
                            ),
                          ),
                        ),
                      ],
                      Padding(
                        padding: const EdgeInsets.all(16),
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
                                    color: accent.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color: accent.withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: Text(
                                    post.tag.toUpperCase(),
                                    style: TextStyle(
                                      color: accent,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                if (post.hasExpiry)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.45),
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      post.expiryLabel().toUpperCase(),
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const Spacer(),
                            if (post.title.isNotEmpty)
                              Text(
                                post.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.2,
                                ),
                              ),
                            if (post.message.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                post.message,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),
        const Divider(color: Colors.white12, height: 1),
        const SizedBox(height: 18),
      ],
    );
  }

  void _showAnnouncementDetailSheet(
    BuildContext context,
    GymAnnouncement post,
    SmartGymState state,
  ) {
    final bytes = _tryDecodeBase64(post.imageBase64);
    final isOffer = post.tag.toLowerCase() == 'offer';
    final accent = isOffer ? AppTheme.ownerGold : AppTheme.trainerCyan;
    final gymName = state.currentGym.name;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF141822),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: accent.withValues(alpha: 0.45)),
                    ),
                    child: Text(
                      post.tag.toUpperCase(),
                      style: TextStyle(
                        color: accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    post.expiryLabel(),
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: Colors.white54),
                  ),
                ],
              ),
              if (bytes != null) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: Image.memory(bytes, fit: BoxFit.cover),
                  ),
                ),
              ],
              if (post.title.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  post.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                  ),
                ),
              ],
              if (post.message.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  post.message,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () async {
                  final text = Uri.encodeComponent(
                    'Hi $gymName, I saw "${post.title.isNotEmpty ? post.title : post.tag}" on the app and would like more details!',
                  );
                  final uri = Uri.parse('https://wa.me/?text=$text');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.chat_rounded, size: 18),
                label: const Text(
                  'Enquire on WhatsApp',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                ),
              ),
            ],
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
        const SizedBox(height: 22),
        const Divider(color: Colors.white12, height: 1),
        const SizedBox(height: 18),
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.trainerCyan,
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.trainerCyan.withValues(alpha: 0.7),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 7),
            const Expanded(
              child: Text(
                'GROUP CLASSES & WORKSHOPS',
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
        const SizedBox(height: 12),
        ...classes.map((cls) {
          final myBooking = _findMyEnrollment(
            cls,
            member,
            state.authenticatedPhone,
          );
          final isEnrolled = myBooking != null;
          final isConfirmed = myBooking?.isConfirmed == true;
          final isPending = myBooking?.isPending == true;
          final accent = cls.isPaid ? AppTheme.ownerGold : AppTheme.trainerCyan;

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: CredMetalCard(
              glowColor: isConfirmed
                  ? AppTheme.trainerCyan
                  : isPending
                      ? AppTheme.amber
                      : accent,
              borderRadius: 20,
              padding: const EdgeInsets.all(16),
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
                              : '${cls.spotsRemaining} SPOTS LEFT',
                          style: TextStyle(
                            color: cls.isFull ? AppTheme.danger : Colors.white54,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    cls.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        size: 13.5,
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
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (isEnrolled && isConfirmed) ...[
                        Container(
                          key: ValueKey('customer_class_enrolled_${cls.id}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.trainerCyan.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: AppTheme.trainerCyan.withValues(alpha: 0.5),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.verified_rounded,
                                size: 14,
                                color: AppTheme.trainerCyan,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'ENROLLED',
                                style: TextStyle(
                                  color: AppTheme.trainerCyan,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.7,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (myBooking.hasPaymentProof) ...[
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () => showPaymentProofViewer(
                              context,
                              title: '${cls.title} • Receipt',
                              base64Image: myBooking.paymentProofBase64,
                            ),
                            icon: const Icon(
                              Icons.receipt_long_rounded,
                              size: 15,
                              color: AppTheme.ownerGold,
                            ),
                            label: const Text(
                              'View Receipt',
                              style: TextStyle(
                                color: AppTheme.ownerGold,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ] else if (isEnrolled && isPending) ...[
                        Container(
                          key: ValueKey('customer_class_pending_${cls.id}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.amber.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color: AppTheme.amber.withValues(alpha: 0.5),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.hourglass_top_rounded,
                                size: 13.5,
                                color: AppTheme.amber,
                              ),
                              SizedBox(width: 5),
                              Text(
                                'RESERVED • PAY AT DESK',
                                style: TextStyle(
                                  color: AppTheme.amber,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ] else if (cls.isFull) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: const Text(
                            'BATCH FULL',
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ] else ...[
                        Expanded(
                          child: SizedBox(
                            height: 38,
                            child: FilledButton(
                              key: ValueKey('customer_class_book_${cls.id}'),
                              style: FilledButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: Colors.black,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(11),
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
                                  status: cls.isPaid ? 'pending' : 'confirmed',
                                  paidAmountInr: 0,
                                  paymentMode: cls.isPaid ? 'Cash' : 'Included',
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
                                    ? 'RESERVE SPOT • ₹${cls.priceInr}'
                                    : 'BOOK FREE SPOT',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.6,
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
        }),
      ],
    );
  }
}

/// Unified dark CRED-style My Payments & Receipts sheet showing Membership, PT,
/// and Group Class payments + viewable proof screenshots uploaded by staff.
void showCustomerPaymentsSheet(BuildContext context, SmartGymState state) {
  final member = state.currentMember;
  final paidClasses = <(GymClass, ClassEnrollment)>[];
  for (final cls in state.gymClasses) {
    final e = _findMyEnrollment(cls, member, state.authenticatedPhone);
    if (e != null && (cls.isPaid || e.paidAmountInr > 0 || e.hasPaymentProof)) {
      paidClasses.add((cls, e));
    }
  }

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF141822),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.82,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            key: const ValueKey('customer_payments_sheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppTheme.ownerGold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: AppTheme.ownerGold.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Icon(
                      Icons.receipt_long_rounded,
                      color: AppTheme.ownerGold,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'MY PAYMENTS & RECEIPTS',
                          style: TextStyle(
                            color: AppTheme.ownerGold,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.3,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Verified by Gym Desk',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, color: Colors.white54),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // 1. Gym Membership / PT Receipt Card
              if (member != null)
                _ReceiptTile(
                  category: member.isPtClient
                      ? 'MEMBERSHIP + PERSONAL TRAINING'
                      : 'GYM MEMBERSHIP',
                  title: member.planTitle,
                  subtitle:
                      '${member.joinedDate} → ${member.expiryDate} • ${member.paymentMode}'
                      '${member.assignedTrainer?.isNotEmpty == true ? '\nCoach: ${member.assignedTrainer}' : ''}',
                  amountLabel: '₹${member.feePaid}',
                  statusLabel: member.hasDue
                      ? 'DUE ₹${member.dueAmount}'
                      : 'PAID ✓',
                  statusColor:
                      member.hasDue ? AppTheme.amber : AppTheme.trainerCyan,
                  proofBase64: member.paymentProofBase64,
                  onViewProof: () => showPaymentProofViewer(
                    ctx,
                    title: '${member.planTitle} • Payment Proof',
                    base64Image: member.paymentProofBase64,
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No payment records found yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                ),

              // 2. Paid Group Class Receipts
              if (paidClasses.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'GROUP CLASSES & WORKSHOPS',
                  style: TextStyle(
                    color: Colors.white38,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.3,
                  ),
                ),
                const SizedBox(height: 10),
                ...paidClasses.map((pair) {
                  final cls = pair.$1;
                  final enr = pair.$2;
                  final paid = enr.isConfirmed;
                  final amt = enr.paidAmountInr > 0
                      ? enr.paidAmountInr
                      : cls.priceInr;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _ReceiptTile(
                      category: cls.topic.toUpperCase(),
                      title: cls.title,
                      subtitle:
                          '${cls.scheduleSummary} • ${enr.paymentMode}',
                      amountLabel: '₹$amt',
                      statusLabel: paid ? 'PAID ✓' : 'PAY AT DESK',
                      statusColor:
                          paid ? AppTheme.trainerCyan : AppTheme.amber,
                      proofBase64: enr.paymentProofBase64,
                      onViewProof: () => showPaymentProofViewer(
                        ctx,
                        title: '${cls.title} • Payment Proof',
                        base64Image: enr.paymentProofBase64,
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _ReceiptTile extends StatelessWidget {
  const _ReceiptTile({
    required this.category,
    required this.title,
    required this.subtitle,
    required this.amountLabel,
    required this.statusLabel,
    required this.statusColor,
    required this.proofBase64,
    required this.onViewProof,
  });

  final String category;
  final String title;
  final String subtitle;
  final String amountLabel;
  final String statusLabel;
  final Color statusColor;
  final String proofBase64;
  final VoidCallback onViewProof;

  @override
  Widget build(BuildContext context) {
    final hasProof = proofBase64.trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF1B202C),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  category,
                  style: const TextStyle(
                    color: AppTheme.ownerGold,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: statusColor.withValues(alpha: 0.45)),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 11.5,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                amountLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          if (hasProof) ...[
            const SizedBox(height: 10),
            const Divider(color: Colors.white10, height: 1),
            const SizedBox(height: 8),
            GestureDetector(
              onTap: onViewProof,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.image_outlined,
                    size: 15,
                    color: AppTheme.trainerCyan,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'View Payment Proof Screenshot',
                    style: TextStyle(
                      color: AppTheme.trainerCyan,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
