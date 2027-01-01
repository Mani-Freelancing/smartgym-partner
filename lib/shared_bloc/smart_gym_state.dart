import 'package:equatable/equatable.dart';
import 'package:flutter/material.dart';
import '../domain/models/gym_announcement.dart';
import '../domain/models/gym_class.dart';
import '../domain/models/gym_member.dart';
import '../domain/models/gym_tenant.dart';
import '../domain/models/machine_guide.dart';
import '../domain/models/meal_review_item.dart';
import '../domain/models/missing_member.dart';
import '../domain/models/partner_role.dart';
import '../domain/models/removed_record.dart';
import '../domain/models/trainer_attendance_log.dart';
import '../domain/models/trainer_join_request.dart';
import '../domain/models/trainer_profile.dart';
import '../domain/models/walk_in_enquiry.dart';

class SmartGymState extends Equatable {
  final List<GymTenant> gyms;
  final int selectedGymIndex;
  final bool isAuthChecking;
  final bool isPartnerLoggedIn;
  final bool needsOnboarding;
  final bool isOnboardingBusy;
  final String authenticatedPhone;
  final String authenticatedRole;
  final String? authError;
  final PartnerRole partnerRole;
  final String loggedInTrainerName;
  final List<GymMember> members;
  final List<TrainerProfile> trainers;
  final List<WalkInEnquiry> enquiries;
  final bool isMembershipExpired;
  final bool isPtUnlocked;
  final bool isMembershipFrozen;
  final int freezeDaysLeft;
  final int wheyScoopsLeft;
  final int streakDays;
  final int crowdDelta;
  final List<MachineGuide> machineGuides;
  final List<GymClass> gymClasses;
  final List<GymAnnouncement> announcements;
  final List<MealReviewItem> mealQueue;
  final List<MissingMember> missingMembers;
  final List<TrainerJoinRequest> trainerRequests;
  final String? pendingApprovalGymName;
  final List<RemovedRecord> removedRecords;
  final List<TrainerAttendanceLog> trainerAttendanceLogs;
  final GymMember? currentMember;
  final bool memberLookupResolved;
  final String calendarDateKey;

  const SmartGymState({
    required this.gyms,
    this.selectedGymIndex = 0,
    this.isAuthChecking = false,
    this.isPartnerLoggedIn = false,
    this.needsOnboarding = false,
    this.isOnboardingBusy = false,
    this.authenticatedPhone = '',
    this.authenticatedRole = '',
    this.authError,
    this.partnerRole = PartnerRole.owner,
    this.loggedInTrainerName = '',
    required this.members,
    required this.trainers,
    required this.enquiries,
    this.isMembershipExpired = false,
    this.isPtUnlocked = false,
    this.isMembershipFrozen = false,
    this.freezeDaysLeft = 15,
    this.wheyScoopsLeft = 5,
    this.streakDays = 0,
    this.crowdDelta = 0,
    required this.machineGuides,
    this.gymClasses = const [],
    this.announcements = const [],
    required this.mealQueue,
    required this.missingMembers,
    this.trainerRequests = const [],
    this.pendingApprovalGymName,
    this.removedRecords = const [],
    this.trainerAttendanceLogs = const [],
    this.currentMember,
    this.memberLookupResolved = false,
    this.calendarDateKey = '',
  });

  static const GymTenant emptyGym = GymTenant(
    id: '',
    name: 'SmartGym Partner',
    area: '',
    headTrainer: '',
    brandColor: Color(0xFFE5C158),
    activeCrowd: 0,
    maxCapacity: 60,
    monthlyFee: 1500,
    ptFee: 6000,
  );

  GymTenant get currentGym =>
      (gyms.isNotEmpty && selectedGymIndex < gyms.length)
          ? gyms[selectedGymIndex]
          : emptyGym;

  /// Returns the earliest active paid branch in [gyms] (the Flagship branch),
  /// or `null` when no branch has an active paid subscription yet.
  GymTenant? flagshipPaidBranch([DateTime? now]) {
    GymTenant? best;
    int? bestStart;
    for (final g in gyms) {
      final s = g.subscription;
      if (s.isTrial || s.isReadOnlyLocked(now)) continue;
      final start = s.startedAtMs > 0 ? s.startedAtMs : 9007199254740991;
      if (best == null || start < bestStart!) {
        best = g;
        bestStart = start;
      }
    }
    return best;
  }

  /// True when [gymId] qualifies for Multi-Branch Expansion VIP pricing
  /// (`₹8,999/yr` or `₹999/mo`) because another branch is already active & paid.
  bool isGymExpansionVip(String gymId, [DateTime? now]) {
    if (gymId.isEmpty) return false;
    final flagship = flagshipPaidBranch(now);
    return flagship != null && flagship.id != gymId;
  }

  bool isCurrentGymExpansionVip([DateTime? now]) =>
      isGymExpansionVip(currentGym.id, now);

  bool isFlagshipBranchYearly([DateTime? now]) =>
      flagshipPaidBranch(now)?.subscription.isYearly ?? false;

  int get liveCrowd =>
      (currentGym.activeCrowdForDate() + crowdDelta)
          .clamp(0, currentGym.maxCapacity);

  // Computed Owner CEO metrics (100% live from real members)
  int get totalMonthlyRevenue =>
      members.fold<int>(0, (sum, m) => sum + m.feePaid);

  int get totalPendingDues =>
      members.fold<int>(0, (sum, m) => sum + m.dueAmount);

  List<GymMember> get dueMembers =>
      members.where((m) => m.hasDue).toList();

  int get activeMembersCount => members.where((m) => !m.isExpired).length;

  List<GymMember> get activeMembers => GymMember.sortNewestJoinedFirst(
        members.where((m) => !m.isExpired).toList(),
      );

  List<GymMember> get membersInFloor =>
      members.where((m) => m.isInFloorToday()).toList();

  List<TrainerProfile> get trainersOnFloor =>
      trainers.where((t) => t.isCheckedInToday()).toList();

  List<GymMember> get expiringOrExpiredMembers =>
      members.where((m) => m.daysLeft <= 5).toList();

  List<GymMember> get ptMembers =>
      members.where((m) => m.isPtClient).toList();

  static String _last10Digits(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 10) return digits.substring(digits.length - 10);
    return digits;
  }

  /// Returns `true` when [t] represents the currently signed-in trainer.
  bool isCurrentTrainerProfile(TrainerProfile t) {
    if (partnerRole != PartnerRole.trainer) return false;
    final authDigits = _last10Digits(authenticatedPhone);
    final profDigits = _last10Digits(t.phone);
    if (authDigits.length == 10 && profDigits.length == 10) {
      return authDigits == profDigits;
    }
    final loggedName = loggedInTrainerName.trim().toLowerCase();
    return loggedName.isNotEmpty && t.name.trim().toLowerCase() == loggedName;
  }

  /// The [TrainerProfile] matching the signed-in trainer in [trainers], if any.
  TrainerProfile? get loggedInTrainerProfile {
    if (partnerRole != PartnerRole.trainer) return null;
    for (final t in trainers) {
      if (isCurrentTrainerProfile(t)) return t;
    }
    return null;
  }

  bool get isLoggedInTrainerOnDutyToday =>
      loggedInTrainerProfile?.isCheckedInToday() ?? false;

  SmartGymState copyWith({
    List<GymTenant>? gyms,
    int? selectedGymIndex,
    bool? isAuthChecking,
    bool? isPartnerLoggedIn,
    bool? needsOnboarding,
    bool? isOnboardingBusy,
    String? authenticatedPhone,
    String? authenticatedRole,
    String? authError,
    bool clearAuthError = false,
    PartnerRole? partnerRole,
    String? loggedInTrainerName,
    List<GymMember>? members,
    List<TrainerProfile>? trainers,
    List<WalkInEnquiry>? enquiries,
    bool? isMembershipExpired,
    bool? isPtUnlocked,
    bool? isMembershipFrozen,
    int? freezeDaysLeft,
    int? wheyScoopsLeft,
    int? streakDays,
    int? crowdDelta,
    List<MachineGuide>? machineGuides,
    List<GymClass>? gymClasses,
    List<GymAnnouncement>? announcements,
    List<MealReviewItem>? mealQueue,
    List<MissingMember>? missingMembers,
    List<TrainerJoinRequest>? trainerRequests,
    String? pendingApprovalGymName,
    bool clearPendingApproval = false,
    List<RemovedRecord>? removedRecords,
    List<TrainerAttendanceLog>? trainerAttendanceLogs,
    GymMember? currentMember,
    bool clearCurrentMember = false,
    bool? memberLookupResolved,
    String? calendarDateKey,
  }) {
    return SmartGymState(
      gyms: gyms ?? this.gyms,
      selectedGymIndex: selectedGymIndex ?? this.selectedGymIndex,
      isAuthChecking: isAuthChecking ?? this.isAuthChecking,
      isPartnerLoggedIn: isPartnerLoggedIn ?? this.isPartnerLoggedIn,
      needsOnboarding: needsOnboarding ?? this.needsOnboarding,
      isOnboardingBusy: isOnboardingBusy ?? this.isOnboardingBusy,
      authenticatedPhone: authenticatedPhone ?? this.authenticatedPhone,
      authenticatedRole: authenticatedRole ?? this.authenticatedRole,
      authError: clearAuthError ? null : (authError ?? this.authError),
      partnerRole: partnerRole ?? this.partnerRole,
      loggedInTrainerName: loggedInTrainerName ?? this.loggedInTrainerName,
      members: members ?? this.members,
      trainers: trainers ?? this.trainers,
      enquiries: enquiries ?? this.enquiries,
      isMembershipExpired: isMembershipExpired ?? this.isMembershipExpired,
      isPtUnlocked: isPtUnlocked ?? this.isPtUnlocked,
      isMembershipFrozen: isMembershipFrozen ?? this.isMembershipFrozen,
      freezeDaysLeft: freezeDaysLeft ?? this.freezeDaysLeft,
      wheyScoopsLeft: wheyScoopsLeft ?? this.wheyScoopsLeft,
      streakDays: streakDays ?? this.streakDays,
      crowdDelta: crowdDelta ?? this.crowdDelta,
      machineGuides: machineGuides ?? this.machineGuides,
      gymClasses: gymClasses ?? this.gymClasses,
      announcements: announcements ?? this.announcements,
      mealQueue: mealQueue ?? this.mealQueue,
      missingMembers: missingMembers ?? this.missingMembers,
      trainerRequests: trainerRequests ?? this.trainerRequests,
      pendingApprovalGymName: clearPendingApproval
          ? null
          : (pendingApprovalGymName ?? this.pendingApprovalGymName),
      removedRecords: removedRecords ?? this.removedRecords,
      trainerAttendanceLogs:
          trainerAttendanceLogs ?? this.trainerAttendanceLogs,
      currentMember:
          clearCurrentMember ? null : (currentMember ?? this.currentMember),
      memberLookupResolved: memberLookupResolved ?? this.memberLookupResolved,
      calendarDateKey: calendarDateKey ?? this.calendarDateKey,
    );
  }

  @override
  List<Object?> get props => [
        gyms,
        selectedGymIndex,
        isAuthChecking,
        isPartnerLoggedIn,
        needsOnboarding,
        isOnboardingBusy,
        authenticatedPhone,
        authenticatedRole,
        authError,
        partnerRole,
        loggedInTrainerName,
        members,
        trainers,
        enquiries,
        isMembershipExpired,
        isPtUnlocked,
        isMembershipFrozen,
        freezeDaysLeft,
        wheyScoopsLeft,
        streakDays,
        crowdDelta,
        machineGuides,
        gymClasses,
        announcements,
        mealQueue,
        missingMembers,
        trainerRequests,
        pendingApprovalGymName,
        removedRecords,
        trainerAttendanceLogs,
        currentMember,
        memberLookupResolved,
        calendarDateKey,
      ];
}
