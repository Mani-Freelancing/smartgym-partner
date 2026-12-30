import 'package:equatable/equatable.dart';
import '../domain/models/gym_announcement.dart';
import '../domain/models/gym_class.dart';
import '../domain/models/gym_fee_plan.dart';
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

sealed class SmartGymEvent extends Equatable {
  const SmartGymEvent();

  @override
  List<Object?> get props => [];
}

class SelectGymTenantEvent extends SmartGymEvent {
  final int gymIndex;
  const SelectGymTenantEvent(this.gymIndex);

  @override
  List<Object?> get props => [gymIndex];
}

class CustomizeCurrentGymEvent extends SmartGymEvent {
  final String name;
  final String area;
  final String headTrainer;

  const CustomizeCurrentGymEvent({
    required this.name,
    required this.area,
    required this.headTrainer,
  });

  @override
  List<Object?> get props => [name, area, headTrainer];
}

class SwitchPartnerRoleEvent extends SmartGymEvent {
  final PartnerRole role;
  const SwitchPartnerRoleEvent(this.role);

  @override
  List<Object?> get props => [role];
}

class LoginPartnerEvent extends SmartGymEvent {
  final PartnerRole role;
  final String phone;
  final String? trainerName;

  const LoginPartnerEvent({
    required this.role,
    required this.phone,
    this.trainerName,
  });

  @override
  List<Object?> get props => [role, phone, trainerName];
}

class LogoutPartnerEvent extends SmartGymEvent {
  const LogoutPartnerEvent();
}

// --- TRAINER OPERATIONS EVENTS (Updates Owner Dashboard Live!) ---

class AddNewGymMemberEvent extends SmartGymEvent {
  final String name;
  final String gender;
  final String phone;
  final String planTitle;
  final int feePaid;
  final int ptFeePaid;
  final int dueAmount;
  final int daysValid;
  final bool isPtClient;
  final String? assignedTrainer;
  final String addedByTrainer;
  final String? joinedDate;
  final String? expiryDate;
  final double currentWeightKg;
  final String paymentMode;
  final String paymentReference;
  final String paymentProofBase64;
  final String? convertedFromEnquiryId;

  const AddNewGymMemberEvent({
    required this.name,
    this.gender = '',
    required this.phone,
    required this.planTitle,
    required this.feePaid,
    this.ptFeePaid = 0,
    this.dueAmount = 0,
    required this.daysValid,
    required this.isPtClient,
    this.assignedTrainer,
    required this.addedByTrainer,
    this.joinedDate,
    this.expiryDate,
    this.currentWeightKg = 70.0,
    this.paymentMode = 'Cash',
    this.paymentReference = '',
    this.paymentProofBase64 = '',
    this.convertedFromEnquiryId,
  });

  @override
  List<Object?> get props => [
        name,
        gender,
        phone,
        planTitle,
        feePaid,
        ptFeePaid,
        dueAmount,
        daysValid,
        isPtClient,
        assignedTrainer,
        addedByTrainer,
        joinedDate,
        expiryDate,
        currentWeightKg,
        paymentMode,
        paymentReference,
        paymentProofBase64,
        convertedFromEnquiryId,
      ];
}

class CollectMemberDueEvent extends SmartGymEvent {
  final String memberId;
  final int duePaid;

  const CollectMemberDueEvent({
    required this.memberId,
    required this.duePaid,
  });

  @override
  List<Object?> get props => [memberId, duePaid];
}

class AddWalkInEnquiryEvent extends SmartGymEvent {
  final String name;
  final String phone;
  final String interestedPlan;
  final String loggedByTrainer;

  const AddWalkInEnquiryEvent({
    required this.name,
    required this.phone,
    required this.interestedPlan,
    required this.loggedByTrainer,
  });

  @override
  List<Object?> get props => [name, phone, interestedPlan, loggedByTrainer];
}

class ConvertEnquiryToMemberEvent extends SmartGymEvent {
  final int enquiryIndex;
  const ConvertEnquiryToMemberEvent(this.enquiryIndex);

  @override
  List<Object?> get props => [enquiryIndex];
}

class MarkTrainerDutyCheckInEvent extends SmartGymEvent {
  final int trainerIndex;
  const MarkTrainerDutyCheckInEvent(this.trainerIndex);

  @override
  List<Object?> get props => [trainerIndex];
}

class UpdateMemberWeightEvent extends SmartGymEvent {
  final String memberId;
  final double newWeightKg;

  const UpdateMemberWeightEvent({
    required this.memberId,
    required this.newWeightKg,
  });

  @override
  List<Object?> get props => [memberId, newWeightKg];
}

class AddMachineGuideEvent extends SmartGymEvent {
  final String code;
  final String name;
  final String muscle;
  final String mistakeTip;
  final String videoUrl;
  final String trainerName;
  final String localVideoPath;
  final List<MachineExercise> exercises;

  const AddMachineGuideEvent({
    required this.code,
    required this.name,
    required this.muscle,
    required this.mistakeTip,
    this.videoUrl = '',
    this.trainerName = '',
    this.localVideoPath = '',
    this.exercises = const [],
  });

  @override
  List<Object?> get props => [
        code,
        name,
        muscle,
        mistakeTip,
        videoUrl,
        trainerName,
        localVideoPath,
        exercises,
      ];
}

class UpdateMachineGuideEvent extends SmartGymEvent {
  final String code;
  final String name;
  final String muscle;
  final String mistakeTip;
  final String videoUrl;
  final String trainerName;
  final String localVideoPath;
  final List<MachineExercise> exercises;

  const UpdateMachineGuideEvent({
    required this.code,
    required this.name,
    required this.muscle,
    required this.mistakeTip,
    this.videoUrl = '',
    this.trainerName = '',
    this.localVideoPath = '',
    this.exercises = const [],
  });

  @override
  List<Object?> get props => [
        code,
        name,
        muscle,
        mistakeTip,
        videoUrl,
        trainerName,
        localVideoPath,
        exercises,
      ];
}

class DeleteMachineVideoEvent extends SmartGymEvent {
  final String code;

  const DeleteMachineVideoEvent({required this.code});

  @override
  List<Object?> get props => [code];
}

class DeleteMachineGuideEvent extends SmartGymEvent {
  final String code;

  const DeleteMachineGuideEvent({required this.code});

  @override
  List<Object?> get props => [code];
}

// --- GROUP CLASSES & WORKSHOPS EVENTS ---

class SyncGymClassesEvent extends SmartGymEvent {
  final List<GymClass> classes;

  const SyncGymClassesEvent(this.classes);

  @override
  List<Object?> get props => [classes];
}

class AddGymClassEvent extends SmartGymEvent {
  final GymClass gymClass;

  const AddGymClassEvent(this.gymClass);

  @override
  List<Object?> get props => [gymClass];
}

class UpdateGymClassEvent extends SmartGymEvent {
  final GymClass gymClass;

  const UpdateGymClassEvent(this.gymClass);

  @override
  List<Object?> get props => [gymClass];
}

class DeleteGymClassEvent extends SmartGymEvent {
  final String classId;

  const DeleteGymClassEvent(this.classId);

  @override
  List<Object?> get props => [classId];
}

class EnrollMemberInClassEvent extends SmartGymEvent {
  final String classId;
  final ClassEnrollment enrollment;

  const EnrollMemberInClassEvent({
    required this.classId,
    required this.enrollment,
  });

  @override
  List<Object?> get props => [classId, enrollment];
}

class ConfirmClassEnrollmentPaymentEvent extends SmartGymEvent {
  final String classId;
  final String memberId;
  final int paidAmountInr;
  final String paymentMode;
  final String paymentProofBase64;

  const ConfirmClassEnrollmentPaymentEvent({
    required this.classId,
    required this.memberId,
    required this.paidAmountInr,
    required this.paymentMode,
    this.paymentProofBase64 = '',
  });

  @override
  List<Object?> get props => [
        classId,
        memberId,
        paidAmountInr,
        paymentMode,
        paymentProofBase64,
      ];
}

class RemoveClassEnrollmentEvent extends SmartGymEvent {
  final String classId;
  final String memberId;

  const RemoveClassEnrollmentEvent({
    required this.classId,
    required this.memberId,
  });

  @override
  List<Object?> get props => [classId, memberId];
}

// --- OFFERS & ANNOUNCEMENTS EVENTS ---

class SyncGymAnnouncementsEvent extends SmartGymEvent {
  final List<GymAnnouncement> announcements;

  const SyncGymAnnouncementsEvent(this.announcements);

  @override
  List<Object?> get props => [announcements];
}

class AddGymAnnouncementEvent extends SmartGymEvent {
  final GymAnnouncement announcement;

  const AddGymAnnouncementEvent(this.announcement);

  @override
  List<Object?> get props => [announcement];
}

class UpdateGymAnnouncementEvent extends SmartGymEvent {
  final GymAnnouncement announcement;

  const UpdateGymAnnouncementEvent(this.announcement);

  @override
  List<Object?> get props => [announcement];
}

class DeleteGymAnnouncementEvent extends SmartGymEvent {
  final String announcementId;

  const DeleteGymAnnouncementEvent(this.announcementId);

  @override
  List<Object?> get props => [announcementId];
}

// --- CUSTOMER & SHARED EVENTS ---

class ToggleMembershipExpiryDemoEvent extends SmartGymEvent {
  const ToggleMembershipExpiryDemoEvent();
}

class SimulateQrCheckInEvent extends SmartGymEvent {
  const SimulateQrCheckInEvent();
}

class CustomerCheckOutEvent extends SmartGymEvent {
  const CustomerCheckOutEvent();
}

class ResetGymFloorCrowdEvent extends SmartGymEvent {
  const ResetGymFloorCrowdEvent();
}

class CheckOutMemberFromFloorEvent extends SmartGymEvent {
  final String memberId;
  const CheckOutMemberFromFloorEvent(this.memberId);

  @override
  List<Object?> get props => [memberId];
}

class RenewMembershipViaUpiEvent extends SmartGymEvent {
  final bool unlockPt;
  const RenewMembershipViaUpiEvent({this.unlockPt = false});

  @override
  List<Object?> get props => [unlockPt];
}

class TogglePeakCrowdSimulationEvent extends SmartGymEvent {
  const TogglePeakCrowdSimulationEvent();
}

class TogglePtLockDemoEvent extends SmartGymEvent {
  final bool? forceUnlocked;
  const TogglePtLockDemoEvent({this.forceUnlocked});

  @override
  List<Object?> get props => [forceUnlocked];
}

class RefillWheyTubEvent extends SmartGymEvent {
  const RefillWheyTubEvent();
}

class ToggleVacationFreezeEvent extends SmartGymEvent {
  final bool isFrozen;
  const ToggleVacationFreezeEvent(this.isFrozen);

  @override
  List<Object?> get props => [isFrozen];
}

class ReviewClientMealEvent extends SmartGymEvent {
  final int mealIndex;
  final String feedback;

  const ReviewClientMealEvent({
    required this.mealIndex,
    required this.feedback,
  });

  @override
  List<Object?> get props => [mealIndex, feedback];
}

class RescueMissingMemberEvent extends SmartGymEvent {
  final int memberIndex;
  const RescueMissingMemberEvent(this.memberIndex);

  @override
  List<Object?> get props => [memberIndex];
}

// --- LIVE FIRESTORE AUTH, ONBOARDING & STREAM SYNC EVENTS ---

class CheckAuthSessionEvent extends SmartGymEvent {
  const CheckAuthSessionEvent();
}

class RefreshGymDataEvent extends SmartGymEvent {
  const RefreshGymDataEvent();
}

class CreateNewGymOnboardingEvent extends SmartGymEvent {
  final String gymName;
  final String area;
  final String ownerName;
  final String gymAudience;
  final String gymTimings;
  final int monthlyFee;
  final int ptFee;
  final int maxCapacity;
  final List<GymFeePlan> feePlans;
  final double? latitude;
  final double? longitude;
  final int checkInRadiusMeters;
  final bool requireGpsCheckIn;

  const CreateNewGymOnboardingEvent({
    required this.gymName,
    required this.area,
    required this.ownerName,
    this.gymAudience = 'Unisex',
    this.gymTimings = GymTenant.defaultTimings,
    this.monthlyFee = 1500,
    this.ptFee = 6000,
    this.maxCapacity = 60,
    this.feePlans = const [],
    this.latitude,
    this.longitude,
    this.checkInRadiusMeters = 100,
    this.requireGpsCheckIn = true,
  });

  @override
  List<Object?> get props => [
        gymName,
        area,
        ownerName,
        gymAudience,
        gymTimings,
        monthlyFee,
        ptFee,
        maxCapacity,
        feePlans,
        latitude,
        longitude,
        checkInRadiusMeters,
        requireGpsCheckIn,
      ];
}

class AddTrainerToGymEvent extends SmartGymEvent {
  final String name;
  final String phone;
  final String specialty;
  final String shiftSlot;
  final int commissionPercent;

  const AddTrainerToGymEvent({
    required this.name,
    required this.phone,
    this.specialty = 'Floor & Transformation Coach',
    this.shiftSlot = 'Morning (6–10 AM)',
    this.commissionPercent = 50,
  });

  @override
  List<Object?> get props => [
        name,
        phone,
        specialty,
        shiftSlot,
        commissionPercent,
      ];
}

class JoinGymWithInviteQrEvent extends SmartGymEvent {
  final String gymId;
  final String inviteCode;
  final String trainerName;

  const JoinGymWithInviteQrEvent({
    required this.gymId,
    required this.inviteCode,
    required this.trainerName,
  });

  @override
  List<Object?> get props => [gymId, inviteCode, trainerName];
}

class RemoveTrainerFromGymEvent extends SmartGymEvent {
  final String trainerId;
  final String phone;
  final String trainerName;
  final String details;

  const RemoveTrainerFromGymEvent({
    required this.trainerId,
    required this.phone,
    required this.trainerName,
    this.details = 'Floor Trainer',
  });

  @override
  List<Object?> get props => [trainerId, phone, trainerName, details];
}

class RemoveMemberFromGymEvent extends SmartGymEvent {
  final String memberId;
  final String phone;
  final String memberName;
  final String details;

  const RemoveMemberFromGymEvent({
    required this.memberId,
    required this.phone,
    required this.memberName,
    this.details = 'Gym Member',
  });

  @override
  List<Object?> get props => [memberId, phone, memberName, details];
}

class SyncGymTenantEvent extends SmartGymEvent {
  final GymTenant gym;
  const SyncGymTenantEvent(this.gym);

  @override
  List<Object?> get props => [gym];
}

class SyncMembersEvent extends SmartGymEvent {
  final List<GymMember> members;
  const SyncMembersEvent(this.members);

  @override
  List<Object?> get props => [members];
}

class SyncTrainersEvent extends SmartGymEvent {
  final List<TrainerProfile> trainers;
  const SyncTrainersEvent(this.trainers);

  @override
  List<Object?> get props => [trainers];
}

class SyncEnquiriesEvent extends SmartGymEvent {
  final List<WalkInEnquiry> enquiries;
  const SyncEnquiriesEvent(this.enquiries);

  @override
  List<Object?> get props => [enquiries];
}

class SyncMachinesEvent extends SmartGymEvent {
  final List<MachineGuide> machines;
  const SyncMachinesEvent(this.machines);

  @override
  List<Object?> get props => [machines];
}

class SyncMealsEvent extends SmartGymEvent {
  final List<MealReviewItem> meals;
  const SyncMealsEvent(this.meals);

  @override
  List<Object?> get props => [meals];
}

class SyncMissingMembersEvent extends SmartGymEvent {
  final List<MissingMember> missingMembers;
  const SyncMissingMembersEvent(this.missingMembers);

  @override
  List<Object?> get props => [missingMembers];
}

class SyncTrainerRequestsEvent extends SmartGymEvent {
  final List<TrainerJoinRequest> requests;
  const SyncTrainerRequestsEvent(this.requests);

  @override
  List<Object?> get props => [requests];
}

class ApproveTrainerRequestEvent extends SmartGymEvent {
  final TrainerJoinRequest request;
  const ApproveTrainerRequestEvent(this.request);

  @override
  List<Object?> get props => [request];
}

class RejectTrainerRequestEvent extends SmartGymEvent {
  final String requestId;
  const RejectTrainerRequestEvent(this.requestId);

  @override
  List<Object?> get props => [requestId];
}

class CancelPendingRequestEvent extends SmartGymEvent {
  const CancelPendingRequestEvent();
}

class SyncRemovedRecordsEvent extends SmartGymEvent {
  final List<RemovedRecord> records;
  const SyncRemovedRecordsEvent(this.records);

  @override
  List<Object?> get props => [records];
}

class SyncTrainerAttendanceLogsEvent extends SmartGymEvent {
  final List<TrainerAttendanceLog> logs;
  const SyncTrainerAttendanceLogsEvent(this.logs);

  @override
  List<Object?> get props => [logs];
}

class UpdateGymSettingsEvent extends SmartGymEvent {
  final String name;
  final String area;
  final String? gymAudience;
  final String? gymTimings;
  final int monthlyFee;
  final int ptFee;
  final int maxCapacity;
  final List<GymFeePlan>? feePlans;
  final double? latitude;
  final double? longitude;
  final bool clearLocation;
  final int? checkInRadiusMeters;
  final bool? requireGpsCheckIn;
  final bool? ptSplitExcludesBaseFee;
  final bool? strictTrainerMode;

  const UpdateGymSettingsEvent({
    required this.name,
    required this.area,
    this.gymAudience,
    this.gymTimings,
    required this.monthlyFee,
    required this.ptFee,
    required this.maxCapacity,
    this.feePlans,
    this.latitude,
    this.longitude,
    this.clearLocation = false,
    this.checkInRadiusMeters,
    this.requireGpsCheckIn,
    this.ptSplitExcludesBaseFee,
    this.strictTrainerMode,
  });

  @override
  List<Object?> get props => [
        name,
        area,
        gymAudience,
        gymTimings,
        monthlyFee,
        ptFee,
        maxCapacity,
        feePlans,
        latitude,
        longitude,
        clearLocation,
        checkInRadiusMeters,
        requireGpsCheckIn,
        ptSplitExcludesBaseFee,
        strictTrainerMode,
      ];
}

class SyncCurrentMemberEvent extends SmartGymEvent {
  final GymMember? member;
  const SyncCurrentMemberEvent(this.member);

  @override
  List<Object?> get props => [member];
}

class SubmitCustomerMealEvent extends SmartGymEvent {
  final String mealDescription;
  final String macros;

  const SubmitCustomerMealEvent({
    required this.mealDescription,
    required this.macros,
  });

  @override
  List<Object?> get props => [mealDescription, macros];
}

class ImportBulkMembersEvent extends SmartGymEvent {
  final List<GymMember> members;
  const ImportBulkMembersEvent(this.members);

  @override
  List<Object?> get props => [members];
}

class RenewMemberPlanEvent extends SmartGymEvent {
  final String memberId;
  final String planTitle;
  final int feePaid;
  final int ptFeePaid;
  final int dueAmount;
  final String joinedDate;
  final String expiryDate;
  final int daysLeft;
  final bool isPtClient;
  final String? assignedTrainer;
  final String paymentMode;
  final String paymentReference;
  final String paymentProofBase64;

  const RenewMemberPlanEvent({
    required this.memberId,
    required this.planTitle,
    required this.feePaid,
    this.ptFeePaid = 0,
    this.dueAmount = 0,
    required this.joinedDate,
    required this.expiryDate,
    required this.daysLeft,
    required this.isPtClient,
    this.assignedTrainer,
    this.paymentMode = 'Cash',
    this.paymentReference = '',
    this.paymentProofBase64 = '',
  });

  @override
  List<Object?> get props => [
        memberId,
        planTitle,
        feePaid,
        ptFeePaid,
        dueAmount,
        joinedDate,
        expiryDate,
        daysLeft,
        isPtClient,
        assignedTrainer,
        paymentMode,
        paymentReference,
        paymentProofBase64,
      ];
}

class UpdateTrainerDetailsEvent extends SmartGymEvent {
  final String trainerId;
  final String specialty;
  final String shiftSlot;
  final int commissionPercent;

  const UpdateTrainerDetailsEvent({
    required this.trainerId,
    required this.specialty,
    required this.shiftSlot,
    required this.commissionPercent,
  });

  @override
  List<Object?> get props => [
        trainerId,
        specialty,
        shiftSlot,
        commissionPercent,
      ];
}

class ActivateGymSubscriptionEvent extends SmartGymEvent {
  /// `'monthly'` or `'yearly'`
  final String plan;
  final String paymentMode;
  final String paymentReference;
  final String gstNumber;

  const ActivateGymSubscriptionEvent({
    required this.plan,
    required this.paymentMode,
    required this.paymentReference,
    this.gstNumber = '',
  });

  @override
  List<Object?> get props => [
        plan,
        paymentMode,
        paymentReference,
        gstNumber,
      ];
}

/// Activates subscriptions for one or multiple gym branches in a single
/// flexible checkout (e.g. Branch 1 Yearly + Branch 2 Monthly, or only 1 branch).
class ActivateMultiBranchSubscriptionsEvent extends SmartGymEvent {
  /// Map of `gymId -> 'yearly' | 'monthly'`
  final Map<String, String> planByGymId;
  final Map<String, int> amountByGymId;
  final String paymentMode;
  final String paymentReference;

  const ActivateMultiBranchSubscriptionsEvent({
    required this.planByGymId,
    required this.amountByGymId,
    required this.paymentMode,
    required this.paymentReference,
  });

  @override
  List<Object?> get props => [
        planByGymId,
        amountByGymId,
        paymentMode,
        paymentReference,
      ];
}

class UpdateGymMemberDetailsEvent extends SmartGymEvent {
  final String memberId;
  final String name;
  final String gender;
  final String phone;
  final bool isPtClient;
  final String? assignedTrainer;
  final double currentWeightKg;

  const UpdateGymMemberDetailsEvent({
    required this.memberId,
    required this.name,
    required this.gender,
    required this.phone,
    required this.isPtClient,
    this.assignedTrainer,
    required this.currentWeightKg,
  });

  @override
  List<Object?> get props => [
        memberId,
        name,
        gender,
        phone,
        isPtClient,
        assignedTrainer,
        currentWeightKg,
      ];
}

class AddAdditionalGymBranchEvent extends SmartGymEvent {
  final String gymName;
  final String area;
  final String gymAudience;
  final String gymTimings;
  final int monthlyFee;
  final int ptFee;
  final int maxCapacity;
  final List<GymFeePlan> feePlans;
  final double? latitude;
  final double? longitude;
  final int checkInRadiusMeters;
  final bool requireGpsCheckIn;
  final bool ptSplitExcludesBaseFee;
  final bool strictTrainerMode;

  const AddAdditionalGymBranchEvent({
    required this.gymName,
    required this.area,
    this.gymAudience = 'Unisex',
    this.gymTimings = GymTenant.defaultTimings,
    this.monthlyFee = 1500,
    this.ptFee = 5000,
    this.maxCapacity = 60,
    this.feePlans = const [],
    this.latitude,
    this.longitude,
    this.checkInRadiusMeters = 100,
    this.requireGpsCheckIn = false,
    this.ptSplitExcludesBaseFee = true,
    this.strictTrainerMode = true,
  });

  @override
  List<Object?> get props => [
        gymName,
        area,
        gymAudience,
        gymTimings,
        monthlyFee,
        ptFee,
        maxCapacity,
        feePlans,
        latitude,
        longitude,
        checkInRadiusMeters,
        requireGpsCheckIn,
        ptSplitExcludesBaseFee,
        strictTrainerMode,
      ];
}

class DeleteGymBranchEvent extends SmartGymEvent {
  final String gymId;

  const DeleteGymBranchEvent({required this.gymId});

  @override
  List<Object?> get props => [gymId];
}
