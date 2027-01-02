import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../data/repositories/gym_repository.dart';
import '../data/services/firestore_service.dart';
import '../data/services/machine_video_service.dart';
import '../data/services/onboarding_draft_service.dart';
import '../domain/models/gym_fee_plan.dart';
import '../domain/models/gym_member.dart';
import '../domain/models/gym_subscription.dart';
import '../domain/models/gym_tenant.dart';
import '../domain/models/machine_guide.dart';
import '../domain/models/meal_review_item.dart';
import '../domain/models/missing_member.dart';
import '../domain/models/partner_role.dart';
import '../domain/models/removed_record.dart';
import '../domain/models/trainer_attendance_log.dart';
import '../domain/models/trainer_join_request.dart';
import '../domain/models/trainer_profile.dart';
import '../domain/models/gym_announcement.dart';
import '../domain/models/gym_class.dart';
import '../domain/models/walk_in_enquiry.dart';
import 'smart_gym_event.dart';
import 'smart_gym_state.dart';

class SmartGymBloc extends Bloc<SmartGymEvent, SmartGymState> {
  final GymRepository repository;
  final FirestoreService? firestoreService;

  StreamSubscription<GymTenant?>? _gymSub;
  StreamSubscription<List<GymMember>>? _membersSub;
  StreamSubscription<List<TrainerProfile>>? _trainersSub;
  StreamSubscription<List<WalkInEnquiry>>? _enquiriesSub;
  StreamSubscription<List<MachineGuide>>? _machinesSub;
  StreamSubscription<List<GymClass>>? _classesSub;
  StreamSubscription<List<GymAnnouncement>>? _announcementsSub;
  StreamSubscription<List<MealReviewItem>>? _mealsSub;
  StreamSubscription<List<MissingMember>>? _missingSub;
  StreamSubscription<List<TrainerJoinRequest>>? _requestsSub;
  StreamSubscription<PhoneLookupResult?>? _phoneSub;
  StreamSubscription<PhoneLookupResult?>? _onboardingPhoneSub;
  StreamSubscription<List<RemovedRecord>>? _removedSub;
  StreamSubscription<List<TrainerAttendanceLog>>? _trainerAttendanceSub;
  StreamSubscription<GymMember?>? _currentMemberSub;
  String _subscribedGymId = '';
  final Set<String> _upgradedTrainerDutyIds = {};

  SmartGymBloc({
    required this.repository,
    this.firestoreService,
  }) : super(
          firestoreService == null
              ? SmartGymState(
                  gyms: repository.getInitialGyms(),
                  members: repository.getInitialMembers(),
                  trainers: repository.getInitialTrainers(),
                  enquiries: repository.getInitialEnquiries(),
                  machineGuides: repository.getMachineGuides(),
                  mealQueue: repository.getInitialMealQueue(),
                  missingMembers: repository.getInitialMissingMembers(),
                  trainerAttendanceLogs:
                      repository.getInitialTrainerAttendanceLogs(),
                )
              : const SmartGymState(
                  isAuthChecking: true,
                  gyms: [],
                  members: [],
                  trainers: [],
                  enquiries: [],
                  machineGuides: [],
                  mealQueue: [],
                  missingMembers: [],
                ),
        ) {
    on<CheckAuthSessionEvent>(_onCheckAuthSession);
    on<RefreshGymDataEvent>(_onRefreshGymData);
    on<CreateNewGymOnboardingEvent>(_onCreateNewGymOnboarding);
    on<AddTrainerToGymEvent>(_onAddTrainerToGym);
    on<JoinGymWithInviteQrEvent>(_onJoinGymWithInviteQr);
    on<RemoveTrainerFromGymEvent>(_onRemoveTrainerFromGym);
    on<RemoveMemberFromGymEvent>(_onRemoveMemberFromGym);
    on<SyncGymTenantEvent>(_onSyncGymTenant);
    on<SyncMembersEvent>(
      (e, emit) => emit(
        state.copyWith(
          members: e.members.map((m) {
            final cap = GymMember.capitalizeName(m.name);
            return m.name == cap ? m : m.copyWith(name: cap);
          }).toList(),
        ),
      ),
    );
    on<SyncTrainersEvent>(_onSyncTrainers);
    on<SyncEnquiriesEvent>(
      (e, emit) => emit(
        state.copyWith(
          enquiries: e.enquiries.map((enq) {
            final cap = GymMember.capitalizeName(enq.name);
            return enq.name == cap ? enq : enq.copyWith(name: cap);
          }).toList(),
        ),
      ),
    );
    on<SyncMachinesEvent>(_onSyncMachines);
    on<SyncGymClassesEvent>(
      (e, emit) => emit(state.copyWith(gymClasses: e.classes)),
    );
    on<SyncGymAnnouncementsEvent>(
      (e, emit) => emit(state.copyWith(announcements: e.announcements)),
    );
    on<SyncMealsEvent>((e, emit) => emit(state.copyWith(mealQueue: e.meals)));
    on<SyncMissingMembersEvent>(
        (e, emit) => emit(state.copyWith(missingMembers: e.missingMembers)));
    on<SyncTrainerRequestsEvent>(
        (e, emit) => emit(state.copyWith(trainerRequests: e.requests)));
    on<ApproveTrainerRequestEvent>(_onApproveTrainerRequest);
    on<RejectTrainerRequestEvent>(_onRejectTrainerRequest);
    on<CancelPendingRequestEvent>(_onCancelPendingRequest);
    on<SyncRemovedRecordsEvent>(
        (e, emit) => emit(state.copyWith(removedRecords: e.records)));
    on<SyncTrainerAttendanceLogsEvent>(
        (e, emit) => emit(state.copyWith(trainerAttendanceLogs: e.logs)));
    on<UpdateGymSettingsEvent>(_onUpdateGymSettings);
    on<ActivateGymSubscriptionEvent>(_onActivateGymSubscription);
    on<ActivateMultiBranchSubscriptionsEvent>(
      _onActivateMultiBranchSubscriptions,
    );
    on<SyncCurrentMemberEvent>(
      (e, emit) => emit(
        state.copyWith(
          currentMember: e.member,
          clearCurrentMember: e.member == null,
          memberLookupResolved: true,
        ),
      ),
    );
    on<SubmitCustomerMealEvent>(_onSubmitCustomerMeal);
    on<SelectGymTenantEvent>(_onSelectGymTenant);
    on<CustomizeCurrentGymEvent>(_onCustomizeCurrentGym);
    on<SwitchPartnerRoleEvent>(_onSwitchPartnerRole);
    on<LoginPartnerEvent>(_onLoginPartner);
    on<LogoutPartnerEvent>(_onLogoutPartner);
    on<AddNewGymMemberEvent>(_onAddNewGymMember);
    on<CollectMemberDueEvent>(_onCollectMemberDue);
    on<RenewMemberPlanEvent>(_onRenewMemberPlan);
    on<UpdateGymMemberDetailsEvent>(_onUpdateGymMemberDetails);
    on<AddAdditionalGymBranchEvent>(_onAddAdditionalGymBranch);
    on<DeleteGymBranchEvent>(_onDeleteGymBranch);
    on<UpdateTrainerDetailsEvent>(_onUpdateTrainerDetails);
    on<ImportBulkMembersEvent>(_onImportBulkMembers);
    on<AddWalkInEnquiryEvent>(_onAddWalkInEnquiry);
    on<ConvertEnquiryToMemberEvent>(_onConvertEnquiryToMember);
    on<MarkTrainerDutyCheckInEvent>(_onMarkTrainerDutyCheckIn);
    on<UpdateMemberWeightEvent>(_onUpdateMemberWeight);
    on<AddMachineGuideEvent>(_onAddMachineGuide);
    on<UpdateMachineGuideEvent>(_onUpdateMachineGuide);
    on<DeleteMachineVideoEvent>(_onDeleteMachineVideo);
    on<DeleteMachineGuideEvent>(_onDeleteMachineGuide);
    on<AddGymClassEvent>(_onAddGymClass);
    on<UpdateGymClassEvent>(_onUpdateGymClass);
    on<DeleteGymClassEvent>(_onDeleteGymClass);
    on<EnrollMemberInClassEvent>(_onEnrollMemberInClass);
    on<ConfirmClassEnrollmentPaymentEvent>(_onConfirmClassEnrollmentPayment);
    on<RemoveClassEnrollmentEvent>(_onRemoveClassEnrollment);
    on<AddGymAnnouncementEvent>(_onAddGymAnnouncement);
    on<UpdateGymAnnouncementEvent>(_onUpdateGymAnnouncement);
    on<DeleteGymAnnouncementEvent>(_onDeleteGymAnnouncement);
    on<ToggleMembershipExpiryDemoEvent>(_onToggleMembershipExpiryDemo);
    on<SimulateQrCheckInEvent>(_onSimulateQrCheckIn);
    on<CustomerCheckOutEvent>(_onCustomerCheckOut);
    on<ResetGymFloorCrowdEvent>(_onResetGymFloorCrowd);
    on<CheckOutMemberFromFloorEvent>(_onCheckOutMemberFromFloor);
    on<RenewMembershipViaUpiEvent>(_onRenewMembershipViaUpi);
    on<TogglePeakCrowdSimulationEvent>(_onTogglePeakCrowdSimulation);
    on<TogglePtLockDemoEvent>(_onTogglePtLockDemo);
    on<RefillWheyTubEvent>(_onRefillWheyTub);
    on<ToggleVacationFreezeEvent>(_onToggleVacationFreeze);
    on<ReviewClientMealEvent>(_onReviewClientMeal);
    on<RescueMissingMemberEvent>(_onRescueMissingMember);

    if (firestoreService != null) {
      debugPrint(
        '[BLOC][SmartGymBloc.init] firestoreService attached -> dispatching CheckAuthSessionEvent',
      );
      add(const CheckAuthSessionEvent());
    }
  }

  Future<void> _cancelSubscriptions() async {
    final oldSubs = [
      _gymSub,
      _membersSub,
      _trainersSub,
      _enquiriesSub,
      _machinesSub,
      _classesSub,
      _announcementsSub,
      _mealsSub,
      _missingSub,
      _requestsSub,
      _phoneSub,
      _onboardingPhoneSub,
      _removedSub,
      _trainerAttendanceSub,
      _currentMemberSub,
    ];
    _gymSub = null;
    _membersSub = null;
    _trainersSub = null;
    _enquiriesSub = null;
    _machinesSub = null;
    _classesSub = null;
    _announcementsSub = null;
    _mealsSub = null;
    _missingSub = null;
    _requestsSub = null;
    _phoneSub = null;
    _onboardingPhoneSub = null;
    _removedSub = null;
    _trainerAttendanceSub = null;
    _currentMemberSub = null;
    await Future.wait(
      oldSubs.whereType<StreamSubscription<dynamic>>().map((s) => s.cancel()),
    );
  }

  void _onSyncTrainers(
    SyncTrainersEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final fs = firestoreService;
    final gymId =
        state.currentGym.id.isNotEmpty ? state.currentGym.id : _subscribedGymId;
    if (fs == null || gymId.isEmpty) {
      emit(state.copyWith(trainers: event.trainers));
      return;
    }

    final healed = <TrainerProfile>[];
    for (final t in event.trainers) {
      final canHealOwnOrAsOwner = state.partnerRole == PartnerRole.owner ||
          (t.phone.isNotEmpty && t.phone == state.authenticatedPhone);
      if (t.needsCheckInTimestampUpgrade &&
          canHealOwnOrAsOwner &&
          !_upgradedTrainerDutyIds.contains(t.id)) {
        _upgradedTrainerDutyIds.add(t.id);
        final stamp = TrainerProfile.formatCheckInRecord();
        debugPrint(
          '[BLOC][_onSyncTrainers] upgrading legacy "Checked In Now" for ${t.name} -> $stamp',
        );
        healed.add(t.copyWith(morningCheckInTime: stamp));
        _syncAsync(() => fs.markTrainerDuty(gymId, t.id, stamp));
      } else {
        healed.add(t);
      }
    }
    emit(state.copyWith(trainers: healed));
  }

  void _subscribeToGym(
    String gymId, {
    PartnerRole? role,
    String? authRole,
    String? phoneOverride,
  }) {
    final fs = firestoreService;
    if (fs == null || gymId.isEmpty) return;
    final effectiveRole = role ?? state.partnerRole;
    final resolvedAuthRole = (authRole ?? state.authenticatedRole).trim();
    final isMemberOnly = resolvedAuthRole == 'member';
    _subscribedGymId = gymId;
    _upgradedTrainerDutyIds.clear();
    debugPrint(
      '[BLOC][_subscribeToGym] subscribing to gymId=$gymId '
      'role=$effectiveRole authRole=$resolvedAuthRole',
    );
    _cancelSubscriptions();
    _gymSub = fs.watchGym(gymId).listen(
          (gym) {
            if (gym != null) {
              debugPrint(
                '[BLOC][_subscribeToGym.watchGym] gym=${gym.id} (${gym.name})',
              );
              add(SyncGymTenantEvent(gym));
            }
          },
          onError: (Object e, StackTrace st) =>
              debugPrint('[BLOC][_subscribeToGym.watchGym ERROR] $e\n$st'),
        );
    _machinesSub = fs.watchMachines(gymId).listen(
          (list) => add(SyncMachinesEvent(list)),
          onError: (Object e) =>
              debugPrint('[BLOC][_subscribeToGym.watchMachines ERROR] $e'),
        );
    _classesSub = fs.watchGymClasses(gymId).listen(
          (list) => add(SyncGymClassesEvent(list)),
          onError: (Object e) =>
              debugPrint('[BLOC][_subscribeToGym.watchGymClasses ERROR] $e'),
        );
    _announcementsSub = fs.watchGymAnnouncements(gymId).listen(
          (list) => add(SyncGymAnnouncementsEvent(list)),
          onError: (Object e) => debugPrint(
            '[BLOC][_subscribeToGym.watchGymAnnouncements ERROR] $e',
          ),
        );
    final resolvedPhone = (phoneOverride != null && phoneOverride.isNotEmpty)
        ? phoneOverride
        : (fs.currentUser?.phoneNumber ?? state.authenticatedPhone);
    if (!isMemberOnly) {
      _membersSub = fs.watchMembers(gymId).listen(
            (list) => add(SyncMembersEvent(list)),
            onError: (Object e) =>
                debugPrint('[BLOC][_subscribeToGym.watchMembers ERROR] $e'),
          );
      _trainersSub = fs.watchTrainers(gymId).listen(
            (list) => add(SyncTrainersEvent(list)),
            onError: (Object e) =>
                debugPrint('[BLOC][_subscribeToGym.watchTrainers ERROR] $e'),
          );
      _enquiriesSub = fs.watchEnquiries(gymId).listen(
            (list) => add(SyncEnquiriesEvent(list)),
            onError: (Object e) =>
                debugPrint('[BLOC][_subscribeToGym.watchEnquiries ERROR] $e'),
          );
      _mealsSub = fs.watchMeals(gymId).listen(
            (list) => add(SyncMealsEvent(list)),
            onError: (Object e) =>
                debugPrint('[BLOC][_subscribeToGym.watchMeals ERROR] $e'),
          );
      _missingSub = fs.watchMissingMembers(gymId).listen(
            (list) => add(SyncMissingMembersEvent(list)),
            onError: (Object e) => debugPrint(
              '[BLOC][_subscribeToGym.watchMissingMembers ERROR] $e',
            ),
          );
      if (effectiveRole == PartnerRole.owner) {
        _requestsSub = fs.watchTrainerRequests(gymId).listen(
              (list) => add(SyncTrainerRequestsEvent(list)),
              onError: (Object e) => debugPrint(
                '[BLOC][_subscribeToGym.watchTrainerRequests ERROR] $e',
              ),
            );
        _removedSub = fs.watchRemovedLogs(gymId).listen(
              (list) => add(SyncRemovedRecordsEvent(list)),
              onError: (Object e) => debugPrint(
                '[BLOC][_subscribeToGym.watchRemovedLogs ERROR] $e',
              ),
            );
        _trainerAttendanceSub = fs.watchTrainerAttendanceLogs(gymId).listen(
              (list) => add(SyncTrainerAttendanceLogsEvent(list)),
              onError: (Object e) => debugPrint(
                '[BLOC][_subscribeToGym.watchTrainerAttendanceLogs ERROR] $e',
              ),
            );
      } else if (effectiveRole == PartnerRole.trainer &&
          resolvedPhone.isNotEmpty) {
        _trainerAttendanceSub = fs
            .watchSingleTrainerAttendanceLogs(gymId, resolvedPhone)
            .listen(
              (list) => add(SyncTrainerAttendanceLogsEvent(list)),
              onError: (Object e) => debugPrint(
                '[BLOC][_subscribeToGym.watchSingleTrainerAttendanceLogs ERROR] $e',
              ),
            );
      }
    }
    final phone = fs.currentUser?.phoneNumber ?? '';
    if (phone.isNotEmpty) {
      _currentMemberSub = fs.watchMemberByPhone(gymId, phone).listen(
            (m) {
              add(SyncCurrentMemberEvent(m));
            },
            onError: (Object e) => debugPrint(
              '[BLOC][_subscribeToGym.watchMemberByPhone ERROR] $e',
            ),
          );
      _phoneSub = fs.watchPhoneLookup(phone).listen(
        (lookup) {
          if (lookup == null) {
            debugPrint(
              '[BLOC][_subscribeToGym.watchPhoneLookup] phone_index deleted for $phone -> logging out',
            );
            add(const LogoutPartnerEvent());
          }
        },
        onError: (Object e) =>
            debugPrint('[BLOC][_subscribeToGym.watchPhoneLookup ERROR] $e'),
      );
    }
  }

  @override
  Future<void> close() async {
    await _cancelSubscriptions();
    return super.close();
  }

  Future<void> _onRefreshGymData(
    RefreshGymDataEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final now = DateTime.now();
    final todayKey = GymTenant.dateKeyFor(now);
    if (state.calendarDateKey != todayKey ||
        state.members.isNotEmpty ||
        state.currentMember != null) {
      emit(
        state.copyWith(
          calendarDateKey: todayKey,
          members: state.members.map((m) => m.withLiveDaysLeft(now)).toList(),
          currentMember: state.currentMember?.withLiveDaysLeft(now),
        ),
      );
    }
    final fs = firestoreService;
    if (fs == null || !state.isPartnerLoggedIn || state.needsOnboarding) return;
    final phone = fs.currentUser?.phoneNumber ?? '';
    if (phone.isNotEmpty) {
      try {
        final lookup = await fs.lookupPhone(phone);
        if (lookup == null || lookup.gymId.isEmpty) {
          add(const LogoutPartnerEvent());
          return;
        }
      } catch (_) {}
    }
    final gymId = state.currentGym.id;
    if (gymId.isNotEmpty) {
      _subscribeToGym(
        gymId,
        role: state.partnerRole,
        phoneOverride: state.authenticatedPhone,
      );
    }
  }

  void _onSyncGymTenant(
    SyncGymTenantEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final todayKey = GymTenant.dateKeyFor();
    final needsDailyReset = event.gym.isCrowdStaleForDate();
    final effectiveGym = needsDailyReset
        ? event.gym.copyWith(activeCrowd: 0, crowdDate: todayKey)
        : event.gym;

    final existingIndex = state.gyms.indexWhere((g) => g.id == effectiveGym.id);
    if (existingIndex == -1) {
      if (firestoreService != null && state.gyms.isNotEmpty) {
        final appended = [...state.gyms, effectiveGym];
        emit(state.copyWith(
          gyms: appended,
          selectedGymIndex: appended.length - 1,
          crowdDelta: 0,
        ));
      } else {
        emit(state.copyWith(
          gyms: [effectiveGym],
          selectedGymIndex: 0,
          crowdDelta: 0,
        ));
      }
    } else {
      final updated = List<GymTenant>.from(state.gyms);
      updated[existingIndex] = effectiveGym;
      emit(state.copyWith(gyms: updated, crowdDelta: 0));
    }

    // Partners auto-persist the new-day reset to Firestore once per day.
    if (needsDailyReset &&
        state.isPartnerLoggedIn &&
        effectiveGym.id.isNotEmpty) {
      _syncAsync(
        () => firestoreService!.incrementGymCrowd(
          effectiveGym.id,
          0,
          crowdDate: todayKey,
        ),
      );
    }
  }

  void _watchOnboardingApproval(String phone) {
    final fs = firestoreService;
    if (fs == null || phone.isEmpty) return;
    debugPrint('[BLOC][_watchOnboardingApproval] watching $phone');
    _onboardingPhoneSub?.cancel();
    _onboardingPhoneSub = fs.watchPhoneLookup(phone).listen(
      (lookup) {
        if (lookup != null && lookup.gymId.isNotEmpty) {
          debugPrint(
            '[BLOC][_watchOnboardingApproval] approved! phone=$phone gymId=${lookup.gymId}',
          );
          _onboardingPhoneSub?.cancel();
          _onboardingPhoneSub = null;
          add(const CheckAuthSessionEvent());
        }
      },
      onError: (Object e) =>
          debugPrint('[BLOC][_watchOnboardingApproval ERROR] $e'),
    );
  }

  Future<void> _onCheckAuthSession(
    CheckAuthSessionEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final fs = firestoreService;
    if (fs == null) {
      debugPrint('[BLOC][_onCheckAuthSession] offline/no FirestoreService');
      emit(state.copyWith(isAuthChecking: false));
      return;
    }
    final user = fs.currentUser;
    final phone = user?.phoneNumber ?? '';
    debugPrint(
      '[BLOC][_onCheckAuthSession] uid=${user?.uid} phone=$phone',
    );
    if (user == null || phone.isEmpty) {
      debugPrint(
        '[BLOC][_onCheckAuthSession] no signed-in user -> showing Login screen',
      );
      emit(state.copyWith(
        isAuthChecking: false,
        isPartnerLoggedIn: false,
        needsOnboarding: false,
      ));
      return;
    }
    try {
      final lookup = await fs.lookupPhone(phone);
      if (lookup == null || lookup.gymId.isEmpty) {
        final pendingGymName = await fs.lookupPendingGymName(phone);
        debugPrint(
          '[BLOC][_onCheckAuthSession] no gym mapping for $phone -> '
          'needsOnboarding=true pendingGymName=$pendingGymName',
        );
        _watchOnboardingApproval(phone);
        emit(state.copyWith(
          isAuthChecking: false,
          isPartnerLoggedIn: false,
          needsOnboarding: true,
          authenticatedPhone: phone,
          pendingApprovalGymName: pendingGymName,
          clearPendingApproval: pendingGymName == null,
        ));
        return;
      }
      debugPrint(
        '[BLOC][_onCheckAuthSession] SUCCESS role=${lookup.role} gymId=${lookup.gymId}',
      );
      await OnboardingDraftService.clearDraft(phone);
      final role =
          lookup.role == 'trainer' ? PartnerRole.trainer : PartnerRole.owner;
      var ownedGyms = state.gyms;
      var initialIndex = 0;
      if (lookup.role == 'owner') {
        final fetched = await fs.fetchOwnedGyms();
        if (fetched.isNotEmpty) {
          ownedGyms = fetched;
          final idx = fetched.indexWhere((g) => g.id == lookup.gymId);
          initialIndex = idx >= 0 ? idx : 0;
        }
      }
      _subscribeToGym(
        lookup.gymId,
        role: role,
        authRole: lookup.role,
        phoneOverride: phone,
      );
      emit(state.copyWith(
        gyms: ownedGyms,
        selectedGymIndex: initialIndex,
        isAuthChecking: false,
        isPartnerLoggedIn: true,
        needsOnboarding: false,
        authenticatedPhone: phone,
        authenticatedRole: lookup.role,
        partnerRole: role,
        loggedInTrainerName: lookup.name.isEmpty ? 'Partner' : lookup.name,
      ));
    } catch (e, st) {
      debugPrint('[BLOC][_onCheckAuthSession ERROR] $e\n$st');
      emit(state.copyWith(
        isAuthChecking: false,
        isPartnerLoggedIn: false,
      ));
    }
  }

  Future<void> _onCreateNewGymOnboarding(
    CreateNewGymOnboardingEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final fs = firestoreService;
    if (fs == null) return;
    emit(state.copyWith(isOnboardingBusy: true, clearAuthError: true));
    try {
      final phone = state.authenticatedPhone.isNotEmpty
          ? state.authenticatedPhone
          : (fs.currentUser?.phoneNumber ?? '');
      debugPrint(
        '[BLOC][_onCreateNewGymOnboarding] gymName=${event.gymName} ownerPhone=$phone',
      );
      final gymId = await fs.createNewGym(
        gymName: event.gymName,
        area: event.area,
        ownerName: event.ownerName,
        ownerPhone: phone,
        gymAudience: event.gymAudience,
        gymTimings: event.gymTimings,
        monthlyFee: event.monthlyFee,
        ptFee: event.ptFee,
        maxCapacity: event.maxCapacity,
        feePlans: event.feePlans,
        latitude: event.latitude,
        longitude: event.longitude,
        checkInRadiusMeters: event.checkInRadiusMeters,
        requireGpsCheckIn: event.requireGpsCheckIn,
      );
      debugPrint(
        '[BLOC][_onCreateNewGymOnboarding] SUCCESS gymId=$gymId',
      );
      await OnboardingDraftService.clearDraft(phone);
      _subscribeToGym(gymId, role: PartnerRole.owner);
      emit(state.copyWith(
        isOnboardingBusy: false,
        needsOnboarding: false,
        isPartnerLoggedIn: true,
        partnerRole: PartnerRole.owner,
        loggedInTrainerName: event.ownerName.trim(),
      ));
    } catch (e, st) {
      debugPrint('[BLOC][_onCreateNewGymOnboarding ERROR] $e\n$st');
      emit(state.copyWith(
        isOnboardingBusy: false,
        authError: 'Could not register gym: $e',
      ));
    }
  }

  Future<void> _onAddTrainerToGym(
    AddTrainerToGymEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final fs = firestoreService;
    if (fs == null || state.currentGym.id.isEmpty) return;
    await fs.addTrainerToGym(
      gymId: state.currentGym.id,
      name: event.name,
      phone: event.phone,
      specialty: event.specialty,
      shiftSlot: event.shiftSlot,
      commissionPercent: event.commissionPercent,
    );
  }

  Future<void> _onJoinGymWithInviteQr(
    JoinGymWithInviteQrEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final fs = firestoreService;
    if (fs == null) return;
    emit(state.copyWith(isOnboardingBusy: true, clearAuthError: true));
    try {
      final phone = state.authenticatedPhone.isNotEmpty
          ? state.authenticatedPhone
          : (fs.currentUser?.phoneNumber ?? '');
      debugPrint(
        '[BLOC][_onJoinGymWithInviteQr] gymId=${event.gymId} '
        'invite=${event.inviteCode} phone=$phone',
      );
      final gymName = await fs.submitTrainerJoinRequest(
        gymId: event.gymId,
        inviteCode: event.inviteCode,
        trainerName: event.trainerName,
        trainerPhone: phone,
      );
      debugPrint(
        '[BLOC][_onJoinGymWithInviteQr] SUCCESS pending gym=$gymName',
      );
      await OnboardingDraftService.clearDraft(phone);
      emit(state.copyWith(
        isOnboardingBusy: false,
        needsOnboarding: true,
        isPartnerLoggedIn: false,
        pendingApprovalGymName: gymName,
      ));
    } catch (e, st) {
      debugPrint('[BLOC][_onJoinGymWithInviteQr ERROR] $e\n$st');
      emit(state.copyWith(
        isOnboardingBusy: false,
        authError: 'Could not send join request: $e',
      ));
    }
  }

  Future<void> _onApproveTrainerRequest(
    ApproveTrainerRequestEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final fs = firestoreService;
    if (fs == null || state.currentGym.id.isEmpty) return;
    await fs.approveTrainerRequest(
      gymId: state.currentGym.id,
      request: event.request,
    );
  }

  Future<void> _onRejectTrainerRequest(
    RejectTrainerRequestEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final fs = firestoreService;
    if (fs == null || state.currentGym.id.isEmpty) return;
    await fs.rejectTrainerRequest(
      gymId: state.currentGym.id,
      requestId: event.requestId,
    );
  }

  Future<void> _onCancelPendingRequest(
    CancelPendingRequestEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final fs = firestoreService;
    final phone = state.authenticatedPhone.isNotEmpty
        ? state.authenticatedPhone
        : (fs?.currentUser?.phoneNumber ?? '');
    if (fs != null && phone.isNotEmpty) {
      await fs.clearPendingRequest(phone);
    }
    emit(state.copyWith(clearPendingApproval: true));
  }

  Future<void> _onRemoveTrainerFromGym(
    RemoveTrainerFromGymEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final updated =
        state.trainers.where((t) => t.id != event.trainerId).toList();
    final now = DateTime.now();
    final record = RemovedRecord(
      id: 'rem_${now.millisecondsSinceEpoch}',
      type: 'trainer',
      name: event.trainerName,
      phone: event.phone,
      details: event.details,
      removedAtLabel: GymMember.formatDateTimeLabel(now),
    );
    emit(state.copyWith(
      trainers: updated,
      removedRecords: [record, ...state.removedRecords],
    ));
    _syncAsync(
      () => firestoreService!.removeTrainerFromGym(
        gymId: state.currentGym.id,
        trainerId: event.trainerId,
        phone: event.phone,
        name: event.trainerName,
        details: event.details,
      ),
    );
  }

  Future<void> _onRemoveMemberFromGym(
    RemoveMemberFromGymEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final updated =
        state.members.where((m) => m.id != event.memberId).toList();
    final now = DateTime.now();
    final record = RemovedRecord(
      id: 'rem_${now.millisecondsSinceEpoch}',
      type: 'member',
      name: event.memberName,
      phone: event.phone,
      details: event.details,
      removedAtLabel: GymMember.formatDateTimeLabel(now),
    );
    emit(state.copyWith(
      members: updated,
      removedRecords: [record, ...state.removedRecords],
    ));
    _syncAsync(
      () => firestoreService!.removeMemberFromGym(
        gymId: state.currentGym.id,
        memberId: event.memberId,
        phone: event.phone,
        name: event.memberName,
        details: event.details,
      ),
    );
  }

  Future<void> _onUpdateGymSettings(
    UpdateGymSettingsEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    if (state.gyms.isEmpty) return;
    final current = state.currentGym;
    final updatedGyms = List<GymTenant>.from(state.gyms);
    updatedGyms[state.selectedGymIndex] = current.copyWith(
      name: event.name.trim().isEmpty ? current.name : event.name.trim(),
      area: event.area.trim().isEmpty ? current.area : event.area.trim(),
      gymAudience: event.gymAudience != null
          ? GymTenant.normalizeAudience(event.gymAudience)
          : current.gymAudience,
      gymTimings: event.gymTimings != null
          ? GymTenant.normalizeTimings(event.gymTimings)
          : current.gymTimings,
      monthlyFee: event.monthlyFee,
      ptFee: event.ptFee,
      ptSplitExcludesBaseFee:
          event.ptSplitExcludesBaseFee ?? current.ptSplitExcludesBaseFee,
      maxCapacity: event.maxCapacity,
      feePlans: event.feePlans,
      latitude: event.latitude,
      longitude: event.longitude,
      clearLocation: event.clearLocation,
      checkInRadiusMeters: event.checkInRadiusMeters,
      requireGpsCheckIn: event.requireGpsCheckIn,
      strictTrainerMode: event.strictTrainerMode ?? current.strictTrainerMode,
    );
    emit(state.copyWith(gyms: updatedGyms));
    _syncAsync(
      () => firestoreService!.updateGymSettings(
        gymId: current.id,
        name: event.name,
        area: event.area,
        gymAudience: event.gymAudience,
        gymTimings: event.gymTimings,
        monthlyFee: event.monthlyFee,
        ptFee: event.ptFee,
        maxCapacity: event.maxCapacity,
        feePlans: event.feePlans,
        latitude: event.latitude,
        longitude: event.longitude,
        clearLocation: event.clearLocation,
        checkInRadiusMeters: event.checkInRadiusMeters,
        requireGpsCheckIn: event.requireGpsCheckIn,
        ptSplitExcludesBaseFee: event.ptSplitExcludesBaseFee,
        strictTrainerMode: event.strictTrainerMode,
      ),
    );
  }

  Future<void> _onActivateGymSubscription(
    ActivateGymSubscriptionEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    if (state.gyms.isEmpty) return;
    final current = state.currentGym;
    final prev = current.subscription;
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final normalizedPlan = event.plan == 'yearly' ? 'yearly' : 'monthly';
    final isExpansionVip = state.isCurrentGymExpansionVip(now);
    final flagshipYearly = state.isFlagshipBranchYearly(now);

    late final int paidInr;
    late final int nextStartMs;
    late final DateTime nextExpiry;

    if (normalizedPlan == 'yearly') {
      final usedUpgradeCredit = prev.canClaimUpgradeCredit(now);
      paidInr = prev.yearlyPayableTodayFor(
        now: now,
        isExpansionBranch: isExpansionVip,
      );
      if (usedUpgradeCredit && prev.startedAtMs > 0) {
        nextStartMs = prev.startedAtMs;
        nextExpiry = DateTime.fromMillisecondsSinceEpoch(prev.startedAtMs)
            .add(const Duration(days: 365));
      } else if (!prev.isTrial && prev.daysRemaining(now) > 0) {
        nextStartMs = nowMs;
        nextExpiry =
            prev.effectiveExpiryDate(now).add(const Duration(days: 365));
      } else {
        nextStartMs = nowMs;
        nextExpiry = now.add(const Duration(days: 365));
      }
    } else {
      paidInr = prev.monthlyPayableTodayFor(
        isExpansionBranch: isExpansionVip,
        flagshipIsYearly: flagshipYearly,
      );
      if (!prev.isTrial && prev.daysRemaining(now) > 0) {
        nextStartMs = prev.startedAtMs > 0 ? prev.startedAtMs : nowMs;
        nextExpiry =
            prev.effectiveExpiryDate(now).add(const Duration(days: 30));
      } else {
        nextStartMs = nowMs;
        nextExpiry = now.add(const Duration(days: 30));
      }
    }

    final cleanGst = event.gstNumber.trim().toUpperCase();
    final nextSub = GymSubscription(
      plan: normalizedPlan,
      startedAtMs: nextStartMs,
      expiresAtMs: nextExpiry.millisecondsSinceEpoch,
      setupFeePaid: true,
      lastPaidAmountInr: paidInr,
      lastPaymentRef: event.paymentReference.trim(),
      lastPaymentMode: event.paymentMode.trim(),
      gstNumber: cleanGst.isNotEmpty ? cleanGst : prev.gstNumber,
    );

    final updatedGyms = List<GymTenant>.from(state.gyms);
    updatedGyms[state.selectedGymIndex] =
        current.copyWith(subscription: nextSub);
    emit(state.copyWith(gyms: updatedGyms));

    _syncAsync(
      () => firestoreService!.updateGymSubscription(
        gymId: current.id,
        subscription: nextSub,
      ),
    );
  }

  Future<void> _onActivateMultiBranchSubscriptions(
    ActivateMultiBranchSubscriptionsEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    if (state.gyms.isEmpty || event.planByGymId.isEmpty) return;
    final now = DateTime.now();
    final nowMs = now.millisecondsSinceEpoch;
    final updatedGyms = List<GymTenant>.from(state.gyms);
    final updatedSubsToSync = <String, GymSubscription>{};

    for (var i = 0; i < updatedGyms.length; i++) {
      final gym = updatedGyms[i];
      final rawPlan = event.planByGymId[gym.id];
      if (rawPlan != 'yearly' && rawPlan != 'monthly') continue;

      final prev = gym.subscription;
      final paidInr = event.amountByGymId[gym.id] ??
          (rawPlan == 'yearly'
              ? prev.yearlyPayableTodayInr(now)
              : prev.monthlyPayableTodayInr);

      late final int nextStartMs;
      late final DateTime nextExpiry;

      if (rawPlan == 'yearly') {
        final usedUpgradeCredit = prev.canClaimUpgradeCredit(now);
        if (usedUpgradeCredit && prev.startedAtMs > 0) {
          nextStartMs = prev.startedAtMs;
          nextExpiry = DateTime.fromMillisecondsSinceEpoch(prev.startedAtMs)
              .add(const Duration(days: 365));
        } else if (!prev.isTrial && prev.daysRemaining(now) > 0) {
          nextStartMs = nowMs;
          nextExpiry =
              prev.effectiveExpiryDate(now).add(const Duration(days: 365));
        } else {
          nextStartMs = nowMs;
          nextExpiry = now.add(const Duration(days: 365));
        }
      } else {
        if (!prev.isTrial && prev.daysRemaining(now) > 0) {
          nextStartMs = prev.startedAtMs > 0 ? prev.startedAtMs : nowMs;
          nextExpiry =
              prev.effectiveExpiryDate(now).add(const Duration(days: 30));
        } else {
          nextStartMs = nowMs;
          nextExpiry = now.add(const Duration(days: 30));
        }
      }

      final nextSub = GymSubscription(
        plan: rawPlan!,
        startedAtMs: nextStartMs,
        expiresAtMs: nextExpiry.millisecondsSinceEpoch,
        setupFeePaid: true,
        lastPaidAmountInr: paidInr,
        lastPaymentRef: event.paymentReference.trim(),
        lastPaymentMode: event.paymentMode.trim(),
        gstNumber: prev.gstNumber,
      );
      updatedGyms[i] = gym.copyWith(subscription: nextSub);
      if (gym.id.isNotEmpty) {
        updatedSubsToSync[gym.id] = nextSub;
      }
    }

    emit(state.copyWith(gyms: updatedGyms));

    for (final entry in updatedSubsToSync.entries) {
      _syncAsync(
        () => firestoreService!.updateGymSubscription(
          gymId: entry.key,
          subscription: entry.value,
        ),
      );
    }
  }

  void _syncAsync(Future<void> Function() task) {
    if (firestoreService == null) return;
    task().catchError((Object e) {
      debugPrint('Firestore sync error: $e');
    });
  }

  void _onSelectGymTenant(
    SelectGymTenantEvent event,
    Emitter<SmartGymState> emit,
  ) {
    if (event.gymIndex < 0 || event.gymIndex >= state.gyms.length) return;
    final nextGym = state.gyms[event.gymIndex];
    if (firestoreService != null &&
        nextGym.id.isNotEmpty &&
        nextGym.id != state.currentGym.id) {
      emit(
        state.copyWith(
          selectedGymIndex: event.gymIndex,
          crowdDelta: 0,
          members: const [],
          trainers: const [],
          enquiries: const [],
          mealQueue: const [],
          missingMembers: const [],
          trainerRequests: const [],
          removedRecords: const [],
          trainerAttendanceLogs: const [],
        ),
      );
      _subscribeToGym(
        nextGym.id,
        role: state.partnerRole,
        phoneOverride: state.authenticatedPhone,
      );
      return;
    }
    emit(state.copyWith(selectedGymIndex: event.gymIndex, crowdDelta: 0));
  }

  Future<void> _onAddAdditionalGymBranch(
    AddAdditionalGymBranchEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final cleanName = event.gymName.trim();
    final cleanArea = event.area.trim();
    if (cleanName.isEmpty || cleanArea.isEmpty) return;

    final ownerName = state.loggedInTrainerName.trim().isNotEmpty
        ? state.loggedInTrainerName.trim()
        : (state.currentGym.headTrainer.trim().isNotEmpty
            ? state.currentGym.headTrainer.trim()
            : 'Owner');

    final fs = firestoreService;
    if (fs != null) {
      try {
        final created = await fs.createAdditionalGymBranch(
          gymName: cleanName,
          area: cleanArea,
          ownerName: ownerName,
          gymAudience: event.gymAudience,
          gymTimings: event.gymTimings,
          monthlyFee: event.monthlyFee,
          ptFee: event.ptFee,
          maxCapacity: event.maxCapacity,
          feePlans: event.feePlans,
          latitude: event.latitude,
          longitude: event.longitude,
          checkInRadiusMeters: event.checkInRadiusMeters,
          requireGpsCheckIn: event.requireGpsCheckIn,
          ptSplitExcludesBaseFee: event.ptSplitExcludesBaseFee,
          strictTrainerMode: event.strictTrainerMode,
        );
        final updatedGyms = [...state.gyms, created];
        emit(
          state.copyWith(
            gyms: updatedGyms,
            selectedGymIndex: updatedGyms.length - 1,
            crowdDelta: 0,
            members: const [],
            trainers: const [],
            enquiries: const [],
            mealQueue: const [],
            missingMembers: const [],
            trainerRequests: const [],
            removedRecords: const [],
            trainerAttendanceLogs: const [],
          ),
        );
        _subscribeToGym(
          created.id,
          role: state.partnerRole,
          phoneOverride: state.authenticatedPhone,
        );
      } catch (e) {
        debugPrint('[BLOC][_onAddAdditionalGymBranch ERROR] $e');
      }
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final trialExpiresMs = nowMs +
        const Duration(days: GymSubscription.trialDurationDays).inMilliseconds;
    final effectivePlans = event.feePlans.isNotEmpty
        ? event.feePlans
        : GymFeePlan.defaultPlans(
            monthlyFee: event.monthlyFee,
            ptFee: event.ptFee,
          );
    final normalizedAudience = GymTenant.normalizeAudience(event.gymAudience);
    final normalizedTimings = GymTenant.normalizeTimings(event.gymTimings);
    final newBranch = GymTenant(
      id: 'branch_$nowMs',
      name: cleanName,
      area: cleanArea,
      headTrainer: ownerName,
      gymAudience: normalizedAudience,
      gymTimings: normalizedTimings,
      brandColor: const Color(0xFFE5C158),
      activeCrowd: 0,
      crowdDate: GymTenant.dateKeyFor(),
      maxCapacity: event.maxCapacity,
      monthlyFee: event.monthlyFee,
      ptFee: event.ptFee,
      ptSplitExcludesBaseFee: event.ptSplitExcludesBaseFee,
      feePlans: effectivePlans,
      latitude: event.latitude,
      longitude: event.longitude,
      checkInRadiusMeters: event.checkInRadiusMeters,
      requireGpsCheckIn: event.requireGpsCheckIn,
      strictTrainerMode: event.strictTrainerMode,
      subscription: GymSubscription(
        plan: 'trial',
        startedAtMs: nowMs,
        expiresAtMs: trialExpiresMs,
      ),
    );
    final updatedGyms = [...state.gyms, newBranch];
    emit(
      state.copyWith(
        gyms: updatedGyms,
        selectedGymIndex: updatedGyms.length - 1,
        crowdDelta: 0,
      ),
    );
  }

  Future<void> _onDeleteGymBranch(
    DeleteGymBranchEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    // Rule 1: Never delete the owner's last remaining gym branch
    if (state.gyms.length <= 1) return;

    final targetIdx = state.gyms.indexWhere((g) => g.id == event.gymId);
    if (targetIdx == -1) return;

    final targetGym = state.gyms[targetIdx];
    // Rule 4: Never delete a branch with an active paid subscription
    if (!targetGym.subscription.isTrial &&
        targetGym.subscription.daysRemaining() >= 0) {
      return;
    }

    final wasActiveBranch = targetIdx == state.selectedGymIndex;
    final remainingGyms = List<GymTenant>.from(state.gyms)..removeAt(targetIdx);
    final int nextIndex;
    if (wasActiveBranch) {
      nextIndex = 0;
    } else if (targetIdx < state.selectedGymIndex) {
      nextIndex = state.selectedGymIndex - 1;
    } else {
      nextIndex = state.selectedGymIndex;
    }

    final fallbackGym = remainingGyms[nextIndex];
    final fs = firestoreService;

    if (wasActiveBranch && fs != null && fallbackGym.id.isNotEmpty) {
      emit(
        state.copyWith(
          gyms: remainingGyms,
          selectedGymIndex: nextIndex,
          crowdDelta: 0,
          members: const [],
          trainers: const [],
          enquiries: const [],
          mealQueue: const [],
          missingMembers: const [],
          trainerRequests: const [],
          removedRecords: const [],
          trainerAttendanceLogs: const [],
        ),
      );
      _subscribeToGym(
        fallbackGym.id,
        role: state.partnerRole,
        phoneOverride: state.authenticatedPhone,
      );
    } else {
      emit(
        state.copyWith(
          gyms: remainingGyms,
          selectedGymIndex: nextIndex,
          crowdDelta: wasActiveBranch ? 0 : state.crowdDelta,
        ),
      );
    }

    if (fs != null && targetGym.id.isNotEmpty) {
      final ownerPhone = state.authenticatedPhone.isNotEmpty
          ? state.authenticatedPhone
          : (fs.currentUser?.phoneNumber ?? '');
      _syncAsync(
        () => fs.deleteGymBranch(
          gymId: targetGym.id,
          fallbackGymId: remainingGyms.first.id,
          ownerPhone: ownerPhone,
        ),
      );
    }
  }

  void _onUpdateGymMemberDetails(
    UpdateGymMemberDetailsEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final idx = state.members.indexWhere((m) => m.id == event.memberId);
    if (idx == -1) return;
    final prev = state.members[idx];
    final updated = prev.copyWith(
      name: GymMember.capitalizeName(event.name),
      gender: event.gender.trim(),
      phone: event.phone.trim(),
      isPtClient: event.isPtClient,
      assignedTrainer: event.isPtClient ? event.assignedTrainer : null,
      clearAssignedTrainer: !event.isPtClient,
      currentWeightKg: event.currentWeightKg,
    );
    final updatedList = List<GymMember>.from(state.members);
    updatedList[idx] = updated;
    final updatedCurrent = state.currentMember?.id == event.memberId
        ? updated
        : state.currentMember;

    emit(
      state.copyWith(
        members: updatedList,
        currentMember: updatedCurrent,
      ),
    );
    _syncAsync(
      () => firestoreService!.updateMemberDetails(
        gymId: state.currentGym.id,
        oldPhone: prev.phone,
        updatedMember: updated,
      ),
    );
  }

  void _onCustomizeCurrentGym(
    CustomizeCurrentGymEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final updatedGyms = List<GymTenant>.from(state.gyms);
    final current = state.currentGym;
    updatedGyms[state.selectedGymIndex] = current.copyWith(
      name: event.name.trim().isEmpty ? current.name : event.name.trim(),
      area: event.area.trim().isEmpty ? current.area : event.area.trim(),
      headTrainer: event.headTrainer.trim().isEmpty
          ? current.headTrainer
          : event.headTrainer.trim(),
    );
    emit(state.copyWith(gyms: updatedGyms));
  }

  void _onSwitchPartnerRole(
    SwitchPartnerRoleEvent event,
    Emitter<SmartGymState> emit,
  ) {
    emit(state.copyWith(partnerRole: event.role));
  }

  Future<void> _onLoginPartner(
    LoginPartnerEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final fs = firestoreService;
    debugPrint(
      '[BLOC][_onLoginPartner] phone=${event.phone} role=${event.role} '
      'hasFirestore=${fs != null}',
    );
    if (fs == null) {
      // Offline / widget-test mode
      final resolvedName = event.trainerName ?? state.currentGym.headTrainer;
      var updatedLogs = state.trainerAttendanceLogs;
      if (event.role == PartnerRole.trainer) {
        final match = state.trainers.where((t) {
          if (event.phone.isNotEmpty && t.phone == event.phone) return true;
          return t.name.trim().toLowerCase() ==
              resolvedName.trim().toLowerCase();
        }).toList();
        final matched = match.isNotEmpty ? match.first : null;
        final loginLog = TrainerAttendanceLog.fromDateTime(
          trainerId: matched?.id ??
              (event.phone.isNotEmpty ? event.phone : 'trainer'),
          trainerName: matched?.name ?? resolvedName,
          trainerPhone: matched?.phone.isNotEmpty == true
              ? matched!.phone
              : event.phone,
          eventType: 'login',
        );
        updatedLogs = [loginLog, ...updatedLogs];
      }
      emit(
        state.copyWith(
          isPartnerLoggedIn: true,
          authenticatedPhone: event.phone,
          partnerRole: event.role,
          loggedInTrainerName: resolvedName,
          trainerAttendanceLogs: updatedLogs,
        ),
      );
      return;
    }

    emit(state.copyWith(
      isAuthChecking: true,
      clearAuthError: true,
      clearCurrentMember: true,
      memberLookupResolved: false,
    ));
    try {
      final lookup = await fs.lookupPhone(event.phone);
      if (lookup == null || lookup.gymId.isEmpty) {
        final pendingGymName = await fs.lookupPendingGymName(event.phone);
        debugPrint(
          '[BLOC][_onLoginPartner] no phone_index for ${event.phone} -> '
          'needsOnboarding=true pendingGymName=$pendingGymName',
        );
        _watchOnboardingApproval(event.phone);
        emit(state.copyWith(
          isAuthChecking: false,
          isPartnerLoggedIn: false,
          needsOnboarding: true,
          authenticatedPhone: event.phone,
          pendingApprovalGymName: pendingGymName,
          clearPendingApproval: pendingGymName == null,
        ));
        return;
      }
      debugPrint(
        '[BLOC][_onLoginPartner] SUCCESS role=${lookup.role} gymId=${lookup.gymId} '
        'name=${lookup.name}',
      );
      await OnboardingDraftService.clearDraft(event.phone);
      final role =
          lookup.role == 'trainer' ? PartnerRole.trainer : PartnerRole.owner;
      var ownedGyms = state.gyms;
      var initialIndex = 0;
      if (lookup.role == 'owner') {
        final fetched = await fs.fetchOwnedGyms();
        if (fetched.isNotEmpty) {
          ownedGyms = fetched;
          final idx = fetched.indexWhere((g) => g.id == lookup.gymId);
          initialIndex = idx >= 0 ? idx : 0;
        }
      }
      _subscribeToGym(
        lookup.gymId,
        role: role,
        authRole: lookup.role,
        phoneOverride: event.phone,
      );
      if (role == PartnerRole.trainer) {
        _syncAsync(
          () => fs.recordTrainerLogin(
            gymId: lookup.gymId,
            phone: event.phone,
            fallbackName: lookup.name,
          ),
        );
      }
      emit(
        state.copyWith(
          gyms: ownedGyms,
          selectedGymIndex: initialIndex,
          isAuthChecking: false,
          isPartnerLoggedIn: true,
          needsOnboarding: false,
          authenticatedPhone: event.phone,
          authenticatedRole: lookup.role,
          partnerRole: role,
          loggedInTrainerName: lookup.name.isEmpty ? 'Partner' : lookup.name,
        ),
      );
    } catch (e, st) {
      debugPrint('[BLOC][_onLoginPartner ERROR] phone=${event.phone} $e\n$st');
      emit(state.copyWith(
        isAuthChecking: false,
        authError: 'Could not verify account: $e',
      ));
    }
  }

  Future<void> _onLogoutPartner(
    LogoutPartnerEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    debugPrint(
      '[BLOC][_onLogoutPartner] phone=${state.authenticatedPhone}',
    );
    await _cancelSubscriptions();
    if (firestoreService != null) {
      try {
        await firestoreService!.signOut();
      } catch (e) {
        debugPrint('[BLOC][_onLogoutPartner signOut ERROR] $e');
      }
      emit(
        state.copyWith(
          isPartnerLoggedIn: false,
          needsOnboarding: false,
          clearCurrentMember: true,
          memberLookupResolved: false,
          authenticatedPhone: '',
          gyms: const [],
          members: const [],
          trainers: const [],
          enquiries: const [],
          machineGuides: const [],
          mealQueue: const [],
          missingMembers: const [],
          trainerRequests: const [],
          removedRecords: const [],
          trainerAttendanceLogs: const [],
        ),
      );
    } else {
      emit(state.copyWith(isPartnerLoggedIn: false));
    }
  }

  void _onAddNewGymMember(
    AddNewGymMemberEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final fallbackExpiry = today.add(Duration(days: event.daysValid));
    final resolvedJoined = (event.joinedDate?.trim().isNotEmpty ?? false)
        ? event.joinedDate!.trim()
        : GymMember.formatDateTimeLabel(now);
    final resolvedExpiry = (event.expiryDate?.trim().isNotEmpty ?? false)
        ? event.expiryDate!.trim()
        : GymMember.formatDateLabel(fallbackExpiry);
    final newMember = GymMember(
      id: 'mem_${now.millisecondsSinceEpoch}',
      name: GymMember.capitalizeName(event.name),
      gender: event.gender.trim(),
      phone: event.phone.trim(),
      planTitle: event.planTitle,
      feePaid: event.feePaid,
      ptFeePaid: event.ptFeePaid,
      dueAmount: event.dueAmount,
      joinedDate: resolvedJoined,
      expiryDate: resolvedExpiry,
      daysLeft: event.daysValid,
      assignedTrainer: event.assignedTrainer,
      isPtClient: event.isPtClient,
      addedByTrainer: event.addedByTrainer,
      currentWeightKg: event.currentWeightKg,
      paymentMode: event.paymentMode,
      paymentReference: event.paymentReference,
      paymentProofBase64: event.paymentProofBase64,
    );
    final updatedMembers = [newMember, ...state.members];
    final enquiryId = event.convertedFromEnquiryId?.trim() ?? '';
    final updatedEnquiries = enquiryId.isEmpty
        ? state.enquiries
        : state.enquiries
            .map((e) => e.id == enquiryId ? e.copyWith(converted: true) : e)
            .toList();
    emit(
      state.copyWith(
        members: updatedMembers,
        enquiries: updatedEnquiries,
      ),
    );
    _syncAsync(() async {
      if (enquiryId.isNotEmpty) {
        await firestoreService!.markEnquiryConverted(
          state.currentGym.id,
          enquiryId,
        );
      }
      await firestoreService!.addMember(state.currentGym.id, newMember);
    });
  }

  void _onCollectMemberDue(
    CollectMemberDueEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final idx = state.members.indexWhere((m) => m.id == event.memberId);
    if (idx == -1) return;
    final target = state.members[idx];
    final nextFeePaid = target.feePaid + event.duePaid;
    final updatedMember = target.copyWith(
      feePaid: nextFeePaid,
      dueAmount: 0,
    );
    final updatedList = List<GymMember>.from(state.members);
    updatedList[idx] = updatedMember;

    final updatedCurrent = state.currentMember?.id == event.memberId
        ? updatedMember
        : state.currentMember;

    emit(
      state.copyWith(
        members: updatedList,
        currentMember: updatedCurrent,
      ),
    );
    _syncAsync(
      () => firestoreService!.collectMemberDue(
        state.currentGym.id,
        event.memberId,
        nextFeePaid,
      ),
    );
  }

  void _onRenewMemberPlan(
    RenewMemberPlanEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final idx = state.members.indexWhere((m) => m.id == event.memberId);
    if (idx == -1) return;
    final target = state.members[idx];
    final renewed = target.copyWith(
      planTitle: event.planTitle,
      feePaid: event.feePaid,
      ptFeePaid: event.ptFeePaid,
      dueAmount: event.dueAmount,
      joinedDate: event.joinedDate,
      expiryDate: event.expiryDate,
      daysLeft: event.daysLeft,
      assignedTrainer: event.isPtClient ? event.assignedTrainer : null,
      clearAssignedTrainer: !event.isPtClient,
      isPtClient: event.isPtClient,
      paymentMode: event.paymentMode,
      paymentReference: event.paymentReference,
      paymentProofBase64: event.paymentProofBase64,
    );

    final updatedList = List<GymMember>.from(state.members);
    updatedList[idx] = renewed;

    final updatedCurrent = state.currentMember?.id == event.memberId
        ? renewed
        : state.currentMember;

    emit(
      state.copyWith(
        members: updatedList,
        currentMember: updatedCurrent,
      ),
    );
    _syncAsync(
      () => firestoreService!.renewMember(state.currentGym.id, renewed),
    );
  }

  void _onUpdateTrainerDetails(
    UpdateTrainerDetailsEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final idx = state.trainers.indexWhere((t) => t.id == event.trainerId);
    if (idx == -1) return;
    final cleanSpecialty = event.specialty.trim().isEmpty
        ? state.trainers[idx].specialty
        : event.specialty.trim();
    final cleanShift = event.shiftSlot.trim().isEmpty
        ? state.trainers[idx].shiftSlot
        : event.shiftSlot.trim();
    final cleanPct = event.commissionPercent.clamp(0, 100);

    final updatedList = List<TrainerProfile>.from(state.trainers);
    updatedList[idx] = updatedList[idx].copyWith(
      specialty: cleanSpecialty,
      shiftSlot: cleanShift,
      commissionPercent: cleanPct,
    );

    emit(state.copyWith(trainers: updatedList));
    _syncAsync(
      () => firestoreService!.updateTrainerDetails(
        gymId: state.currentGym.id,
        trainerId: event.trainerId,
        specialty: cleanSpecialty,
        shiftSlot: cleanShift,
        commissionPercent: cleanPct,
      ),
    );
  }

  void _onImportBulkMembers(
    ImportBulkMembersEvent event,
    Emitter<SmartGymState> emit,
  ) {
    if (event.members.isEmpty) return;
    final normalized = event.members.map((m) {
      final cap = GymMember.capitalizeName(m.name);
      return m.name == cap ? m : m.copyWith(name: cap);
    }).toList();
    final updated = [...normalized, ...state.members];
    emit(state.copyWith(members: updated));
    final gymId = state.currentGym.id;
    _syncAsync(() async {
      for (final m in normalized) {
        await firestoreService!.addMember(gymId, m);
      }
    });
  }

  void _onAddWalkInEnquiry(
    AddWalkInEnquiryEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final now = DateTime.now();
    final newEnq = WalkInEnquiry(
      id: 'enq_${now.millisecondsSinceEpoch}',
      name: GymMember.capitalizeName(event.name),
      phone: event.phone.trim(),
      interestedPlan: event.interestedPlan,
      loggedByTrainer: event.loggedByTrainer,
      timeLabel: GymMember.formatDateTimeLabel(now),
    );
    emit(state.copyWith(enquiries: [newEnq, ...state.enquiries]));
    _syncAsync(() => firestoreService!.addEnquiry(state.currentGym.id, newEnq));
  }

  void _onConvertEnquiryToMember(
    ConvertEnquiryToMemberEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final enq = state.enquiries[event.enquiryIndex];
    final updatedEnquiries = List<WalkInEnquiry>.from(state.enquiries);
    updatedEnquiries[event.enquiryIndex] = enq.copyWith(converted: true);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final rawPlan = enq.interestedPlan.trim();
    final matchedPlan = state.currentGym.effectiveFeePlans
        .where((pl) => rawPlan.toLowerCase().startsWith(pl.name.toLowerCase()))
        .firstOrNull;
    final isPt = matchedPlan != null
        ? matchedPlan.includesPt
        : RegExp(r'\bpt\b', caseSensitive: false).hasMatch(rawPlan);
    final resolvedFee = matchedPlan?.price ??
        (isPt ? state.currentGym.ptFee : state.currentGym.monthlyFee);
    final expiryDt = (matchedPlan != null && matchedPlan.durationMonths != null)
        ? DateTime(
            today.year,
            today.month + matchedPlan.durationMonths!,
            today.day,
          )
        : today.add(Duration(days: matchedPlan?.durationDays ?? 30));
    final resolvedDays = expiryDt.difference(today).inDays.clamp(1, 3650);
    final matchedTrainer = isPt
        ? state.trainers
            .where(
              (t) =>
                  t.name.trim().toLowerCase() ==
                  enq.loggedByTrainer.trim().toLowerCase(),
            )
            .firstOrNull
            ?.name
        : null;

    final convertedMember = GymMember(
      id: 'mem_${now.millisecondsSinceEpoch}',
      name: GymMember.capitalizeName(enq.name),
      phone: enq.phone,
      planTitle: matchedPlan?.name ?? enq.interestedPlan,
      feePaid: resolvedFee,
      joinedDate: GymMember.formatDateTimeLabel(now),
      expiryDate: GymMember.formatDateLabel(expiryDt),
      daysLeft: resolvedDays,
      assignedTrainer: isPt
          ? (matchedTrainer ??
              (state.trainers.isNotEmpty ? state.trainers.first.name : null))
          : null,
      isPtClient: isPt,
      addedByTrainer: enq.loggedByTrainer,
    );

    emit(
      state.copyWith(
        enquiries: updatedEnquiries,
        members: [convertedMember, ...state.members],
      ),
    );
    _syncAsync(() async {
      await firestoreService!.markEnquiryConverted(state.currentGym.id, enq.id);
      await firestoreService!.addMember(state.currentGym.id, convertedMember);
    });
  }

  void _onMarkTrainerDutyCheckIn(
    MarkTrainerDutyCheckInEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final updated = List<TrainerProfile>.from(state.trainers);
    final trainer = updated[event.trainerIndex];
    final now = DateTime.now();
    final checkInRecord = TrainerProfile.formatCheckInRecord(now);
    updated[event.trainerIndex] = trainer.copyWith(
      isOnDuty: true,
      morningCheckInTime: checkInRecord,
    );
    final resolvedPhone = state.partnerRole == PartnerRole.trainer &&
            state.authenticatedPhone.isNotEmpty
        ? state.authenticatedPhone
        : (trainer.phone.isNotEmpty ? trainer.phone : state.authenticatedPhone);
    final log = TrainerAttendanceLog.fromDateTime(
      trainerId: trainer.id,
      trainerName: trainer.name,
      trainerPhone: resolvedPhone,
      eventType: 'duty_checkin',
      at: now,
    );
    emit(
      state.copyWith(
        trainers: updated,
        trainerAttendanceLogs: [log, ...state.trainerAttendanceLogs],
      ),
    );
    _syncAsync(() async {
      await firestoreService!.markTrainerDuty(
        state.currentGym.id,
        trainer.id,
        checkInRecord,
      );
      await firestoreService!.addTrainerAttendanceLog(
        state.currentGym.id,
        log,
      );
    });
  }

  void _onUpdateMemberWeight(
    UpdateMemberWeightEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final updated = state.members.map((m) {
      if (m.id == event.memberId) {
        return m.copyWith(currentWeightKg: event.newWeightKg);
      }
      return m;
    }).toList();
    emit(state.copyWith(members: updated));
    _syncAsync(
      () => firestoreService!.updateMemberWeight(
        state.currentGym.id,
        event.memberId,
        event.newWeightKg,
      ),
    );
  }

  Future<void> _onSyncMachines(
    SyncMachinesEvent event,
    Emitter<SmartGymState> emit,
  ) async {
    final gymId = state.currentGym.id;
    final existingByCode = <String, MachineGuide>{
      for (final g in state.machineGuides) g.code: g,
    };

    final hydrated = event.machines.map((g) {
      final prev = existingByCode[g.code];
      var nextGuide = g;
      if (!nextGuide.hasRemoteVideo && !nextGuide.hasLocalVideo) {
        final cached = MachineVideoService.findCachedLocalVideoPath(
          gymId,
          g.code,
        );
        final localPath = cached.isNotEmpty
            ? cached
            : (prev?.localVideoPath ?? '');
        if (localPath.isNotEmpty) {
          nextGuide = nextGuide.copyWith(localVideoPath: localPath);
        }
      }
      if (nextGuide.exercises.isNotEmpty) {
        final prevVarLocal = <String, String>{
          if (prev != null)
            for (final ex in prev.exercises)
              if (ex.localVideoPath.isNotEmpty)
                '${ex.muscle.toLowerCase()}::${ex.name.toLowerCase()}':
                    ex.localVideoPath,
        };
        var exChanged = false;
        final mergedEx = <MachineExercise>[];
        for (var i = 0; i < nextGuide.exercises.length; i++) {
          final ex = nextGuide.exercises[i];
          if (ex.hasCustomVideo) {
            mergedEx.add(ex);
            continue;
          }
          final suffix = i == 0 ? '' : '_var_${i + 1}';
          final cachedVar = MachineVideoService.findCachedLocalVideoPath(
            gymId,
            '${g.code}$suffix',
          );
          final key = '${ex.muscle.toLowerCase()}::${ex.name.toLowerCase()}';
          final lp = cachedVar.isNotEmpty
              ? cachedVar
              : (prevVarLocal[key] ?? (i == 0 ? nextGuide.localVideoPath : ''));
          if (lp.isNotEmpty) {
            exChanged = true;
            mergedEx.add(ex.copyWith(localVideoPath: lp));
          } else {
            mergedEx.add(ex);
          }
        }
        if (exChanged) {
          nextGuide = nextGuide.copyWith(exercises: mergedEx);
        }
      }
      return nextGuide;
    }).toList();

    emit(state.copyWith(machineGuides: hydrated));

    if (firestoreService == null || gymId.isEmpty) return;

    // Check persistent app storage for any clips saved before an app restart
    // (including per-variation local clips like QR #1_var_2, _var_3, etc.).
    var changed = false;
    final diskHydrated = <MachineGuide>[];
    for (final g in hydrated) {
      var updated = g;
      if (!updated.hasCustomVideo) {
        final found = await MachineVideoService.findLocalVideoPath(
          gymId: gymId,
          machineCode: g.code,
        );
        if (found.isNotEmpty) {
          changed = true;
          updated = updated.copyWith(localVideoPath: found);
        }
      }
      if (updated.exercises.isNotEmpty) {
        var varChanged = false;
        final nextExList = <MachineExercise>[];
        for (var i = 0; i < updated.exercises.length; i++) {
          final ex = updated.exercises[i];
          if (ex.hasCustomVideo) {
            nextExList.add(ex);
            continue;
          }
          final suffix = i == 0 ? '' : '_var_${i + 1}';
          final foundVar = await MachineVideoService.findLocalVideoPath(
            gymId: gymId,
            machineCode: '${g.code}$suffix',
          );
          if (foundVar.isNotEmpty) {
            varChanged = true;
            changed = true;
            nextExList.add(ex.copyWith(localVideoPath: foundVar));
          } else {
            nextExList.add(ex);
          }
        }
        if (varChanged) {
          updated = updated.copyWith(exercises: nextExList);
        }
      }
      diskHydrated.add(updated);
    }
    if (changed && !emit.isDone) {
      emit(state.copyWith(machineGuides: diskHydrated));
    }
  }

  void _onAddMachineGuide(
    AddMachineGuideEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final nextGuide = MachineGuide(
      code: event.code.trim().isEmpty ? 'QR #19' : event.code.trim(),
      name: event.name.trim(),
      muscle: event.muscle.trim(),
      mistakeTip: event.mistakeTip.trim(),
      videoUrl: event.videoUrl.trim(),
      trainerName: event.trainerName.trim().isNotEmpty
          ? event.trainerName.trim()
          : state.loggedInTrainerName.trim(),
      localVideoPath: event.localVideoPath.trim(),
      exercises: event.exercises,
    );
    emit(state.copyWith(machineGuides: [nextGuide, ...state.machineGuides]));
    _syncAsync(
      () => firestoreService!.addMachineGuide(state.currentGym.id, nextGuide),
    );
  }

  void _onUpdateMachineGuide(
    UpdateMachineGuideEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final cleanCode = event.code.trim();
    final cleanVideoUrl = event.videoUrl.trim();
    final cleanLocalPath = event.localVideoPath.trim();
    final hasAny = cleanVideoUrl.isNotEmpty ||
        cleanLocalPath.isNotEmpty ||
        event.exercises.any((e) => e.hasCustomVideo);
    final cleanTrainer = !hasAny
        ? ''
        : (event.trainerName.trim().isNotEmpty
            ? event.trainerName.trim()
            : state.loggedInTrainerName.trim());
    final updatedGuide = MachineGuide(
      code: cleanCode,
      name: event.name.trim(),
      muscle: event.muscle.trim(),
      mistakeTip: event.mistakeTip.trim(),
      videoUrl: cleanVideoUrl,
      trainerName: cleanTrainer,
      localVideoPath: cleanLocalPath,
      exercises: event.exercises,
    );
    final updatedList = state.machineGuides
        .map((g) => g.code == cleanCode ? updatedGuide : g)
        .toList();
    emit(state.copyWith(machineGuides: updatedList));
    _syncAsync(
      () => firestoreService!.updateMachineGuide(
        state.currentGym.id,
        updatedGuide,
      ),
    );
  }

  void _onDeleteMachineVideo(
    DeleteMachineVideoEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final cleanCode = event.code.trim();
    final updatedList = state.machineGuides
        .map(
          (g) => g.code == cleanCode
              ? g.copyWith(videoUrl: '', trainerName: '', localVideoPath: '')
              : g,
        )
        .toList();
    emit(state.copyWith(machineGuides: updatedList));
    MachineVideoService.deleteLocalVideo(
      gymId: state.currentGym.id,
      machineCode: cleanCode,
    );
    _syncAsync(
      () => firestoreService!.clearMachineGuideVideo(
        state.currentGym.id,
        cleanCode,
      ),
    );
  }

  void _onDeleteMachineGuide(
    DeleteMachineGuideEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final cleanCode = event.code.trim();
    final updatedList = state.machineGuides
        .where((g) => g.code != cleanCode)
        .toList();
    emit(state.copyWith(machineGuides: updatedList));
    MachineVideoService.deleteLocalVideo(
      gymId: state.currentGym.id,
      machineCode: cleanCode,
    );
    _syncAsync(
      () => firestoreService!.deleteMachineGuide(
        state.currentGym.id,
        cleanCode,
      ),
    );
  }

  void _onAddGymClass(
    AddGymClassEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final next = event.gymClass;
    emit(state.copyWith(gymClasses: [next, ...state.gymClasses]));
    _syncAsync(
      () => firestoreService!.addGymClass(state.currentGym.id, next),
    );
  }

  void _onUpdateGymClass(
    UpdateGymClassEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final updated = event.gymClass;
    final nextList = state.gymClasses
        .map((c) => c.id == updated.id ? updated : c)
        .toList();
    emit(state.copyWith(gymClasses: nextList));
    _syncAsync(
      () => firestoreService!.updateGymClass(state.currentGym.id, updated),
    );
  }

  void _onDeleteGymClass(
    DeleteGymClassEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final nextList =
        state.gymClasses.where((c) => c.id != event.classId).toList();
    emit(state.copyWith(gymClasses: nextList));
    _syncAsync(
      () =>
          firestoreService!.deleteGymClass(state.currentGym.id, event.classId),
    );
  }

  void _onEnrollMemberInClass(
    EnrollMemberInClassEvent event,
    Emitter<SmartGymState> emit,
  ) {
    GymClass? updatedClass;
    final nextList = state.gymClasses.map((c) {
      if (c.id != event.classId) return c;
      final filtered = c.enrollments
          .where((e) => e.memberId != event.enrollment.memberId)
          .toList();
      updatedClass = c.copyWith(
        enrollments: [event.enrollment, ...filtered],
      );
      return updatedClass!;
    }).toList();
    if (updatedClass == null) return;
    emit(state.copyWith(gymClasses: nextList));
    _syncAsync(
      () =>
          firestoreService!.updateGymClass(state.currentGym.id, updatedClass!),
    );
  }

  void _onConfirmClassEnrollmentPayment(
    ConfirmClassEnrollmentPaymentEvent event,
    Emitter<SmartGymState> emit,
  ) {
    GymClass? updatedClass;
    final nextList = state.gymClasses.map((c) {
      if (c.id != event.classId) return c;
      final nextEnrollments = c.enrollments.map((e) {
        if (e.memberId != event.memberId) return e;
        return e.copyWith(
          status: 'confirmed',
          paidAmountInr: event.paidAmountInr,
          paymentMode: event.paymentMode,
          paymentProofBase64: event.paymentProofBase64.isNotEmpty
              ? event.paymentProofBase64
              : e.paymentProofBase64,
        );
      }).toList();
      updatedClass = c.copyWith(enrollments: nextEnrollments);
      return updatedClass!;
    }).toList();
    if (updatedClass == null) return;
    emit(state.copyWith(gymClasses: nextList));
    _syncAsync(
      () =>
          firestoreService!.updateGymClass(state.currentGym.id, updatedClass!),
    );
  }

  void _onRemoveClassEnrollment(
    RemoveClassEnrollmentEvent event,
    Emitter<SmartGymState> emit,
  ) {
    GymClass? updatedClass;
    final nextList = state.gymClasses.map((c) {
      if (c.id != event.classId) return c;
      updatedClass = c.copyWith(
        enrollments:
            c.enrollments.where((e) => e.memberId != event.memberId).toList(),
      );
      return updatedClass!;
    }).toList();
    if (updatedClass == null) return;
    emit(state.copyWith(gymClasses: nextList));
    _syncAsync(
      () =>
          firestoreService!.updateGymClass(state.currentGym.id, updatedClass!),
    );
  }

  void _onAddGymAnnouncement(
    AddGymAnnouncementEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final next = event.announcement;
    emit(state.copyWith(announcements: [next, ...state.announcements]));
    _syncAsync(
      () => firestoreService!.addGymAnnouncement(state.currentGym.id, next),
    );
  }

  void _onUpdateGymAnnouncement(
    UpdateGymAnnouncementEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final updated = event.announcement;
    final nextList = state.announcements
        .map((a) => a.id == updated.id ? updated : a)
        .toList();
    emit(state.copyWith(announcements: nextList));
    _syncAsync(
      () => firestoreService!.updateGymAnnouncement(
        state.currentGym.id,
        updated,
      ),
    );
  }

  void _onDeleteGymAnnouncement(
    DeleteGymAnnouncementEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final nextList = state.announcements
        .where((a) => a.id != event.announcementId)
        .toList();
    emit(state.copyWith(announcements: nextList));
    _syncAsync(
      () => firestoreService!.deleteGymAnnouncement(
        state.currentGym.id,
        event.announcementId,
      ),
    );
  }

  void _onToggleMembershipExpiryDemo(
    ToggleMembershipExpiryDemoEvent event,
    Emitter<SmartGymState> emit,
  ) {
    emit(state.copyWith(isMembershipExpired: !state.isMembershipExpired));
  }

  void _onSimulateQrCheckIn(
    SimulateQrCheckInEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final now = DateTime.now();
    final todayKey = GymTenant.dateKeyFor(now);
    final checkInStamp = TrainerProfile.formatCheckInRecord(now);
    final nextScoops = state.wheyScoopsLeft > 1
        ? state.wheyScoopsLeft - 1
        : state.wheyScoopsLeft;
    final nextCrowd = (state.currentGym.activeCrowdForDate(now) + 1)
        .clamp(0, state.currentGym.maxCapacity);
    final currentHours = state.currentGym.hourlyCheckIns;
    final nextHours = List<int>.generate(
      24,
      (h) => h < currentHours.length ? currentHours[h] : 0,
    );
    final currentHour = now.hour.clamp(0, 23);
    nextHours[currentHour] = nextHours[currentHour] + 1;

    final updatedGyms = List<GymTenant>.from(state.gyms);
    if (updatedGyms.isNotEmpty) {
      final idx = state.selectedGymIndex.clamp(0, updatedGyms.length - 1);
      updatedGyms[idx] = updatedGyms[idx].copyWith(
        activeCrowd: nextCrowd,
        crowdDate: todayKey,
        hourlyCheckIns: nextHours,
      );
    }

    String? targetMemberId = state.currentMember?.id;
    final authPhone = state.authenticatedPhone.trim();
    if ((targetMemberId == null || targetMemberId.isEmpty) &&
        authPhone.isNotEmpty) {
      for (final m in state.members) {
        if (m.phone.trim() == authPhone) {
          targetMemberId = m.id;
          break;
        }
      }
    }

    final nextVisits = (state.currentMember?.totalVisits ?? 0) + 1;
    final updatedMembers = targetMemberId == null
        ? state.members
        : state.members
            .map(
              (m) => m.id == targetMemberId
                  ? m.copyWith(
                      isInFloor: true,
                      floorCheckInTime: checkInStamp,
                      totalVisits: m.totalVisits + 1,
                    )
                  : m,
            )
            .toList();
    final updatedCurrentMember = state.currentMember?.copyWith(
      isInFloor: true,
      floorCheckInTime: checkInStamp,
      totalVisits: nextVisits,
    );

    emit(
      state.copyWith(
        gyms: updatedGyms,
        members: updatedMembers,
        currentMember: updatedCurrentMember,
        streakDays: state.streakDays + 1,
        crowdDelta: 0,
        wheyScoopsLeft: nextScoops,
      ),
    );
    if (state.currentGym.id.isNotEmpty) {
      final gymId = state.currentGym.id;
      final memId = targetMemberId;
      _syncAsync(() async {
        await firestoreService!.incrementGymCrowd(
          gymId,
          nextCrowd,
          hourlyCheckIns: nextHours,
          crowdDate: todayKey,
        );
        if (memId != null && memId.isNotEmpty) {
          await firestoreService!.updateMemberFloorStatus(
            gymId: gymId,
            memberId: memId,
            isInFloor: true,
            floorCheckInTime: checkInStamp,
            totalVisits: nextVisits,
          );
        }
      });
    }
  }

  void _onCustomerCheckOut(
    CustomerCheckOutEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final todayKey = GymTenant.dateKeyFor();
    final nextCrowd = (state.currentGym.activeCrowdForDate() - 1)
        .clamp(0, state.currentGym.maxCapacity);
    final updatedGyms = List<GymTenant>.from(state.gyms);
    if (updatedGyms.isNotEmpty) {
      final idx = state.selectedGymIndex.clamp(0, updatedGyms.length - 1);
      updatedGyms[idx] = updatedGyms[idx].copyWith(
        activeCrowd: nextCrowd,
        crowdDate: todayKey,
      );
    }

    String? targetMemberId = state.currentMember?.id;
    final authPhone = state.authenticatedPhone.trim();
    if ((targetMemberId == null || targetMemberId.isEmpty) &&
        authPhone.isNotEmpty) {
      for (final m in state.members) {
        if (m.phone.trim() == authPhone) {
          targetMemberId = m.id;
          break;
        }
      }
    }

    final updatedMembers = targetMemberId == null
        ? state.members
        : state.members
            .map(
              (m) => m.id == targetMemberId ? m.copyWith(isInFloor: false) : m,
            )
            .toList();
    final updatedCurrentMember = state.currentMember?.copyWith(
      isInFloor: false,
    );

    emit(
      state.copyWith(
        gyms: updatedGyms,
        members: updatedMembers,
        currentMember: updatedCurrentMember,
        crowdDelta: 0,
      ),
    );
    if (state.currentGym.id.isNotEmpty) {
      final gymId = state.currentGym.id;
      final memId = targetMemberId;
      final existingStamp = state.currentMember?.floorCheckInTime ?? '';
      _syncAsync(() async {
        await firestoreService!.incrementGymCrowd(
          gymId,
          nextCrowd,
          crowdDate: todayKey,
        );
        if (memId != null && memId.isNotEmpty) {
          await firestoreService!.updateMemberFloorStatus(
            gymId: gymId,
            memberId: memId,
            isInFloor: false,
            floorCheckInTime: existingStamp,
          );
        }
      });
    }
  }

  void _onCheckOutMemberFromFloor(
    CheckOutMemberFromFloorEvent event,
    Emitter<SmartGymState> emit,
  ) {
    GymMember? target;
    for (final m in state.members) {
      if (m.id == event.memberId) {
        target = m;
        break;
      }
    }
    if (target == null || !target.isInFloorToday()) return;

    final todayKey = GymTenant.dateKeyFor();
    final nextCrowd = (state.currentGym.activeCrowdForDate() - 1)
        .clamp(0, state.currentGym.maxCapacity);
    final updatedGyms = List<GymTenant>.from(state.gyms);
    if (updatedGyms.isNotEmpty) {
      final idx = state.selectedGymIndex.clamp(0, updatedGyms.length - 1);
      updatedGyms[idx] = updatedGyms[idx].copyWith(
        activeCrowd: nextCrowd,
        crowdDate: todayKey,
      );
    }
    final updatedMembers = state.members
        .map((m) => m.id == event.memberId ? m.copyWith(isInFloor: false) : m)
        .toList();
    final updatedCurrentMember = state.currentMember?.id == event.memberId
        ? state.currentMember!.copyWith(isInFloor: false)
        : state.currentMember;

    emit(
      state.copyWith(
        gyms: updatedGyms,
        members: updatedMembers,
        currentMember: updatedCurrentMember,
        crowdDelta: 0,
      ),
    );
    if (state.currentGym.id.isNotEmpty) {
      final gymId = state.currentGym.id;
      final stamp = target.floorCheckInTime;
      _syncAsync(() async {
        await firestoreService!.incrementGymCrowd(
          gymId,
          nextCrowd,
          crowdDate: todayKey,
        );
        await firestoreService!.updateMemberFloorStatus(
          gymId: gymId,
          memberId: event.memberId,
          isInFloor: false,
          floorCheckInTime: stamp,
        );
      });
    }
  }

  void _onResetGymFloorCrowd(
    ResetGymFloorCrowdEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final todayKey = GymTenant.dateKeyFor();
    final updatedGyms = List<GymTenant>.from(state.gyms);
    if (updatedGyms.isNotEmpty) {
      final idx = state.selectedGymIndex.clamp(0, updatedGyms.length - 1);
      updatedGyms[idx] = updatedGyms[idx].copyWith(
        activeCrowd: 0,
        crowdDate: todayKey,
      );
    }
    final inFloorIds = state.members
        .where((m) => m.isInFloor)
        .map((m) => m.id)
        .toList();
    final updatedMembers = state.members
        .map((m) => m.isInFloor ? m.copyWith(isInFloor: false) : m)
        .toList();
    final updatedCurrentMember = state.currentMember?.isInFloor == true
        ? state.currentMember!.copyWith(isInFloor: false)
        : state.currentMember;

    emit(
      state.copyWith(
        gyms: updatedGyms,
        members: updatedMembers,
        currentMember: updatedCurrentMember,
        crowdDelta: 0,
      ),
    );
    if (state.currentGym.id.isNotEmpty) {
      final gymId = state.currentGym.id;
      _syncAsync(() async {
        await firestoreService!.incrementGymCrowd(
          gymId,
          0,
          crowdDate: todayKey,
        );
        if (inFloorIds.isNotEmpty) {
          await firestoreService!.clearMembersFloorStatus(gymId, inFloorIds);
        }
      });
    }
  }

  void _onSubmitCustomerMeal(
    SubmitCustomerMealEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final memberName =
        state.currentMember?.respectfulName ?? state.loggedInTrainerName;
    final phone = state.authenticatedPhone.isNotEmpty
        ? state.authenticatedPhone
        : (firestoreService?.currentUser?.phoneNumber ?? '');
    final now = DateTime.now();
    final meal = MealReviewItem(
      id: 'meal_${now.millisecondsSinceEpoch}',
      memberName: memberName.isEmpty ? 'Club Member' : memberName,
      timeLabel: GymMember.formatDateTimeLabel(now),
      mealDescription: event.mealDescription.trim(),
      macros: event.macros.trim(),
      trainerFeedback: '',
    );
    emit(state.copyWith(mealQueue: [meal, ...state.mealQueue]));
    if (state.currentGym.id.isNotEmpty) {
      _syncAsync(
        () => firestoreService!.submitMealSnap(
          gymId: state.currentGym.id,
          meal: meal,
          memberPhone: phone,
        ),
      );
    }
  }

  void _onRenewMembershipViaUpi(
    RenewMembershipViaUpiEvent event,
    Emitter<SmartGymState> emit,
  ) {
    emit(
      state.copyWith(
        isMembershipExpired: false,
        isPtUnlocked: event.unlockPt ? true : state.isPtUnlocked,
      ),
    );
  }

  void _onTogglePeakCrowdSimulation(
    TogglePeakCrowdSimulationEvent event,
    Emitter<SmartGymState> emit,
  ) {
    emit(state.copyWith(crowdDelta: state.crowdDelta == 0 ? 25 : 0));
  }

  void _onTogglePtLockDemo(
    TogglePtLockDemoEvent event,
    Emitter<SmartGymState> emit,
  ) {
    emit(
      state.copyWith(
        isPtUnlocked: event.forceUnlocked ?? !state.isPtUnlocked,
      ),
    );
  }

  void _onRefillWheyTub(
    RefillWheyTubEvent event,
    Emitter<SmartGymState> emit,
  ) {
    emit(state.copyWith(wheyScoopsLeft: 30));
  }

  void _onToggleVacationFreeze(
    ToggleVacationFreezeEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final nextFreezeDays = (event.isFrozen && state.freezeDaysLeft > 0)
        ? state.freezeDaysLeft - 1
        : state.freezeDaysLeft;
    emit(
      state.copyWith(
        isMembershipFrozen: event.isFrozen,
        freezeDaysLeft: nextFreezeDays,
      ),
    );
  }

  void _onReviewClientMeal(
    ReviewClientMealEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final updatedMeals = List<MealReviewItem>.from(state.mealQueue);
    final meal = updatedMeals[event.mealIndex];
    updatedMeals[event.mealIndex] = meal.copyWith(
      trainerFeedback: event.feedback,
    );
    emit(state.copyWith(mealQueue: updatedMeals));
    _syncAsync(
      () => firestoreService!.updateMealFeedback(
        state.currentGym.id,
        meal.id,
        event.feedback,
      ),
    );
  }

  void _onRescueMissingMember(
    RescueMissingMemberEvent event,
    Emitter<SmartGymState> emit,
  ) {
    final updatedMembers = List<MissingMember>.from(state.missingMembers);
    final missing = updatedMembers[event.memberIndex];
    updatedMembers[event.memberIndex] = missing.copyWith(contacted: true);
    emit(state.copyWith(missingMembers: updatedMembers));
    _syncAsync(
      () => firestoreService!.markMissingMemberContacted(
        state.currentGym.id,
        missing.id,
      ),
    );
  }
}
