import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../../domain/models/gym_announcement.dart';
import '../../domain/models/gym_class.dart';
import '../../domain/models/gym_fee_plan.dart';
import '../../domain/models/gym_member.dart';
import '../../domain/models/gym_subscription.dart';
import '../../domain/models/gym_tenant.dart';
import '../../domain/models/machine_guide.dart';
import '../../domain/models/meal_review_item.dart';
import '../../domain/models/missing_member.dart';
import '../../domain/models/removed_record.dart';
import '../../domain/models/trainer_attendance_log.dart';
import '../../domain/models/trainer_join_request.dart';
import '../../domain/models/trainer_profile.dart';
import '../../domain/models/walk_in_enquiry.dart';

class PhoneLookupResult {
  final String phone;
  final String role;
  final String gymId;
  final String name;

  const PhoneLookupResult({
    required this.phone,
    required this.role,
    required this.gymId,
    required this.name,
  });
}

class FirestoreService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  User? get currentUser => _auth.currentUser;

  Future<void> signOut() async {
    debugPrint(
      '[FIRESTORE][signOut] project=${_db.app.options.projectId} '
      'uid=${_auth.currentUser?.uid}',
    );
    await _auth.signOut();
  }

  Future<PhoneLookupResult?> lookupPhone(String phone) async {
    final project = _db.app.options.projectId;
    debugPrint(
      '[FIRESTORE][lookupPhone] GET phone_index/$phone project=$project '
      'uid=${_auth.currentUser?.uid}',
    );
    try {
      DocumentSnapshot<Map<String, dynamic>> doc;
      try {
        doc = await _db
            .collection('phone_index')
            .doc(phone)
            .get(const GetOptions(source: Source.server));
      } catch (_) {
        doc = await _db.collection('phone_index').doc(phone).get();
      }
      if (!doc.exists || doc.data() == null) {
        debugPrint(
          '[FIRESTORE][lookupPhone] NOT FOUND phone_index/$phone',
        );
        return null;
      }
      final data = doc.data()!;
      final result = PhoneLookupResult(
        phone: phone,
        role: (data['role'] ?? 'owner') as String,
        gymId: (data['gymId'] ?? '') as String,
        name: (data['name'] ?? '') as String,
      );
      debugPrint(
        '[FIRESTORE][lookupPhone] FOUND phone=$phone role=${result.role} '
        'gymId=${result.gymId} name=${result.name}',
      );
      return result;
    } catch (e, st) {
      debugPrint(
        '[FIRESTORE][lookupPhone ERROR] phone=$phone project=$project '
        'error=$e\n$st',
      );
      rethrow;
    }
  }

  Stream<PhoneLookupResult?> watchPhoneLookup(String phone) {
    debugPrint(
      '[FIRESTORE][watchPhoneLookup] LISTEN phone_index/$phone '
      'project=${_db.app.options.projectId}',
    );
    return _db.collection('phone_index').doc(phone).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) {
        debugPrint(
          '[FIRESTORE][watchPhoneLookup] snapshot missing for $phone',
        );
        return null;
      }
      final data = doc.data()!;
      final res = PhoneLookupResult(
        phone: phone,
        role: (data['role'] ?? 'owner') as String,
        gymId: (data['gymId'] ?? '') as String,
        name: (data['name'] ?? '') as String,
      );
      debugPrint(
        '[FIRESTORE][watchPhoneLookup] snapshot phone=$phone role=${res.role} gymId=${res.gymId}',
      );
      return res;
    });
  }

  /// Creates a brand-new gym tenant and binds the owner's phone in `phone_index`
  /// in a single atomic batch.
  Future<String> createNewGym({
    required String gymName,
    required String area,
    required String ownerName,
    required String ownerPhone,
    String gymAudience = 'Unisex',
    String gymTimings = GymTenant.defaultTimings,
    int monthlyFee = 1500,
    int ptFee = 6000,
    int maxCapacity = 60,
    List<GymFeePlan> feePlans = const [],
    double? latitude,
    double? longitude,
    int checkInRadiusMeters = 100,
    bool requireGpsCheckIn = true,
    bool ptSplitExcludesBaseFee = true,
    bool strictTrainerMode = true,
  }) async {
    final slug = gymName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final shortTs =
        (DateTime.now().millisecondsSinceEpoch % 100000).toString();
    final gymId = '${slug.isEmpty ? 'gym' : slug}_$shortTs';
    final uid = _auth.currentUser?.uid ?? '';
    final effectivePlans = feePlans.isNotEmpty
        ? feePlans
        : GymFeePlan.defaultPlans(monthlyFee: monthlyFee, ptFee: ptFee);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final trialExpiresMs = nowMs +
        const Duration(days: GymSubscription.trialDurationDays).inMilliseconds;

    final gymPayload = <String, dynamic>{
      'id': gymId,
      'name': gymName.trim(),
      'area': area.trim(),
      'headTrainer': ownerName.trim(),
      'gymAudience': GymTenant.normalizeAudience(gymAudience),
      'gymTimings': GymTenant.normalizeTimings(gymTimings),
      'monthlyFee': monthlyFee,
      'ptFee': ptFee,
      'feePlans': effectivePlans.map((p) => p.toJson()).toList(),
      'activeCrowd': 0,
      'crowdDate': GymTenant.dateKeyFor(),
      'maxCapacity': maxCapacity,
      'checkInRadiusMeters': checkInRadiusMeters,
      'requireGpsCheckIn': requireGpsCheckIn,
      'ptSplitExcludesBaseFee': ptSplitExcludesBaseFee,
      'strictTrainerMode': strictTrainerMode,
      'subscriptionPlan': 'trial',
      'subscriptionStartedAtMs': nowMs,
      'subscriptionExpiresAtMs': trialExpiresMs,
      'setupFeePaid': false,
      'ownerUid': uid,
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (latitude != null && longitude != null) {
      gymPayload['latitude'] = latitude;
      gymPayload['longitude'] = longitude;
    }

    debugPrint(
      '[FIRESTORE][createNewGym] START project=${_db.app.options.projectId} '
      'gymId=$gymId ownerUid=$uid ownerPhone=$ownerPhone',
    );
    final batch = _db.batch();
    final gymRef = _db.collection('gyms').doc(gymId);
    batch.set(gymRef, gymPayload);

    final phoneRef = _db.collection('phone_index').doc(ownerPhone);
    batch.set(phoneRef, {
      'phone': ownerPhone,
      'role': 'owner',
      'gymId': gymId,
      'uid': uid,
      'name': ownerName.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();
    debugPrint('[FIRESTORE][createNewGym] SUCCESS gymId=$gymId');
    return gymId;
  }

  Future<void> updateGymSettings({
    required String gymId,
    required String name,
    required String area,
    String? gymAudience,
    String? gymTimings,
    required int monthlyFee,
    required int ptFee,
    required int maxCapacity,
    List<GymFeePlan>? feePlans,
    double? latitude,
    double? longitude,
    bool clearLocation = false,
    int? checkInRadiusMeters,
    bool? requireGpsCheckIn,
    bool? ptSplitExcludesBaseFee,
    bool? strictTrainerMode,
  }) async {
    final updates = <String, dynamic>{
      'name': name.trim(),
      'area': area.trim(),
      'monthlyFee': monthlyFee,
      'ptFee': ptFee,
      'maxCapacity': maxCapacity,
    };
    if (gymAudience != null) {
      updates['gymAudience'] = GymTenant.normalizeAudience(gymAudience);
    }
    if (gymTimings != null) {
      updates['gymTimings'] = GymTenant.normalizeTimings(gymTimings);
    }
    if (feePlans != null) {
      updates['feePlans'] = feePlans.map((p) => p.toJson()).toList();
    }
    if (clearLocation) {
      updates['latitude'] = FieldValue.delete();
      updates['longitude'] = FieldValue.delete();
    } else if (latitude != null && longitude != null) {
      updates['latitude'] = latitude;
      updates['longitude'] = longitude;
    }
    if (checkInRadiusMeters != null) {
      updates['checkInRadiusMeters'] = checkInRadiusMeters;
    }
    if (requireGpsCheckIn != null) {
      updates['requireGpsCheckIn'] = requireGpsCheckIn;
    }
    if (ptSplitExcludesBaseFee != null) {
      updates['ptSplitExcludesBaseFee'] = ptSplitExcludesBaseFee;
    }
    if (strictTrainerMode != null) {
      updates['strictTrainerMode'] = strictTrainerMode;
    }
    await _db.collection('gyms').doc(gymId).update(updates);
  }

  Future<void> setPtSplitExcludesBaseFee({
    required String gymId,
    required bool excludesBaseFee,
  }) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .update({'ptSplitExcludesBaseFee': excludesBaseFee});
  }

  Future<void> setStrictTrainerMode({
    required String gymId,
    required bool strictTrainerMode,
  }) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .update({'strictTrainerMode': strictTrainerMode});
  }

  Future<void> updateGymSubscription({
    required String gymId,
    required GymSubscription subscription,
  }) async {
    await _db.collection('gyms').doc(gymId).update({
      'subscriptionPlan': subscription.plan,
      'subscriptionStartedAtMs': subscription.startedAtMs,
      'subscriptionExpiresAtMs': subscription.expiresAtMs,
      'setupFeePaid': subscription.setupFeePaid,
      'lastPaidAmountInr': subscription.lastPaidAmountInr,
      'lastPaymentRef': subscription.lastPaymentRef,
      'lastPaymentMode': subscription.lastPaymentMode,
      'gstNumber': subscription.gstNumber,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Builds a concise diagnostic summary when a gym settings write is denied.
  Future<String> diagnoseGymWriteAccess(String gymId) async {
    try {
      final user = _auth.currentUser;
      final phone = user?.phoneNumber ?? '';
      final uid = user?.uid ?? '';
      final phoneSnap = phone.isNotEmpty
          ? await _db.collection('phone_index').doc(phone).get()
          : null;
      final gymSnap = await _db.collection('gyms').doc(gymId).get();
      final d = gymSnap.data();
      final phoneRole = phoneSnap?.data()?['role'] ?? 'missing';
      final phoneGym = phoneSnap?.data()?['gymId'] ?? 'missing';
      final ownerUid = d?['ownerUid'] ?? 'missing';
      final crowd = d?['activeCrowd'];
      final cap = d?['maxCapacity'];
      final headLen = (d?['headTrainer']?.toString() ?? '').length;
      final keys = d?.keys.join(',') ?? 'none';
      final summary =
          'uidMatch=${ownerUid == uid}, ownerEmpty=${ownerUid == ''}, '
          'phoneRole=$phoneRole, phoneGym=$phoneGym, '
          'crowd=$crowd/$cap (${crowd.runtimeType}/${cap.runtimeType}), '
          'headLen=$headLen, docKeys=[$keys]';
      debugPrint('GYM_SAVE_DIAG: $summary');
      return summary;
    } catch (diagErr) {
      debugPrint('GYM_SAVE_DIAG error: $diagErr');
      return 'diagError=$diagErr';
    }
  }

  /// Owner adds a trainer to their gym and registers their phone in `phone_index`.
  Future<void> addTrainerToGym({
    required String gymId,
    required String name,
    required String phone,
    String specialty = 'Floor & Transformation Coach',
    String shiftSlot = 'Morning (6–10 AM)',
    int commissionPercent = 50,
  }) async {
    final trainerId = 'tr_${DateTime.now().millisecondsSinceEpoch}';
    final batch = _db.batch();
    batch.set(
      _db.collection('gyms').doc(gymId).collection('trainers').doc(trainerId),
      {
        'id': trainerId,
        'name': name.trim(),
        'phone': phone.trim(),
        'specialty': specialty.trim(),
        'shiftSlot': shiftSlot.trim(),
        'morningCheckInTime': 'Not Checked In',
        'isOnDuty': false,
        'commissionPercent': commissionPercent.clamp(0, 100),
      },
    );
    batch.set(
      _db.collection('phone_index').doc(phone.trim()),
      {
        'phone': phone.trim(),
        'role': 'trainer',
        'gymId': gymId,
        'uid': '',
        'name': name.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
    );
    await batch.commit();
  }

  /// Returns an active staff invite code for `gymId`, creating one if needed.
  Future<String> ensureActiveInviteCode(String gymId, String gymName) async {
    final invitesRef = _db.collection('gyms').doc(gymId).collection('invites');
    final existing =
        await invitesRef.where('active', isEqualTo: true).limit(1).get();
    if (existing.docs.isNotEmpty) {
      return existing.docs.first.id;
    }
    final code = 'INV${(DateTime.now().millisecondsSinceEpoch % 1000000)}';
    await invitesRef.doc(code).set({
      'code': code,
      'gymId': gymId,
      'gymName': gymName,
      'active': true,
      'createdByUid': _auth.currentUser?.uid ?? '',
      'createdAt': FieldValue.serverTimestamp(),
    });
    return code;
  }

  /// Trainer submits a join request after scanning the Owner's Staff Invite QR.
  /// Owner must approve this request before the trainer gains access.
  Future<String> submitTrainerJoinRequest({
    required String gymId,
    required String inviteCode,
    required String trainerName,
    required String trainerPhone,
  }) async {
    final inviteDoc = await _db
        .collection('gyms')
        .doc(gymId)
        .collection('invites')
        .doc(inviteCode)
        .get();
    if (!inviteDoc.exists || (inviteDoc.data()?['active'] != true)) {
      throw Exception('Invalid or expired gym invite QR.');
    }

    final gymName = (inviteDoc.data()?['gymName'] ?? 'this gym') as String;
    final uid = _auth.currentUser?.uid ?? '';
    final requestId = uid.isNotEmpty
        ? uid
        : 'req_${DateTime.now().millisecondsSinceEpoch}';

    final batch = _db.batch();
    batch.set(
      _db
          .collection('gyms')
          .doc(gymId)
          .collection('trainer_requests')
          .doc(requestId),
      {
        'id': requestId,
        'name': trainerName.trim(),
        'phone': trainerPhone,
        'uid': uid,
        'inviteCode': inviteCode,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      },
    );
    batch.set(
      _db.collection('pending_requests').doc(trainerPhone),
      {
        'phone': trainerPhone,
        'gymId': gymId,
        'gymName': gymName,
        'uid': uid,
        'updatedAt': FieldValue.serverTimestamp(),
      },
    );
    await batch.commit();
    return gymName;
  }

  /// Checks if the current trainer phone has a pending approval request.
  Future<String?> lookupPendingGymName(String phone) async {
    debugPrint('[FIRESTORE][lookupPendingGymName] checking pending_requests/$phone');
    try {
      final doc = await _db.collection('pending_requests').doc(phone).get();
      if (!doc.exists || doc.data() == null) {
        debugPrint('[FIRESTORE][lookupPendingGymName] none for $phone');
        return null;
      }
      final data = doc.data()!;
      final gymId = (data['gymId'] ?? '') as String;
      final gymName = (data['gymName'] ?? '') as String;
      if (gymId.isEmpty) return null;
      // Also verify the request doc in trainer_requests still exists (wasn't rejected)
      final uid = _auth.currentUser?.uid ?? '';
      if (uid.isNotEmpty) {
        final reqDoc = await _db
            .collection('gyms')
            .doc(gymId)
            .collection('trainer_requests')
            .doc(uid)
            .get();
        if (!reqDoc.exists) {
          debugPrint(
            '[FIRESTORE][lookupPendingGymName] trainer_requests/$uid missing -> deleting pending_requests/$phone',
          );
          await _db.collection('pending_requests').doc(phone).delete();
          return null;
        }
      }
      final resolved = gymName.isEmpty ? 'this gym' : gymName;
      debugPrint('[FIRESTORE][lookupPendingGymName] FOUND pending gym=$resolved');
      return resolved;
    } catch (e, st) {
      debugPrint('[FIRESTORE][lookupPendingGymName ERROR] $e\n$st');
      return null;
    }
  }

  Future<void> clearPendingRequest(String phone) async {
    try {
      final pendingDoc =
          await _db.collection('pending_requests').doc(phone).get();
      final gymId = (pendingDoc.data()?['gymId'] ?? '') as String;
      final uid = _auth.currentUser?.uid ?? '';
      if (gymId.isNotEmpty && uid.isNotEmpty) {
        await _db
            .collection('gyms')
            .doc(gymId)
            .collection('trainer_requests')
            .doc(uid)
            .delete();
      }
      await _db.collection('pending_requests').doc(phone).delete();
    } catch (_) {}
  }

  Stream<List<TrainerJoinRequest>> watchTrainerRequests(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('trainer_requests')
        .snapshots()
        .map(
          (snap) => snap.docs.map((doc) {
            final d = doc.data();
            return TrainerJoinRequest(
              id: doc.id,
              name: (d['name'] ?? '') as String,
              phone: (d['phone'] ?? '') as String,
              uid: (d['uid'] ?? '') as String,
              inviteCode: (d['inviteCode'] ?? '') as String,
              status: (d['status'] ?? 'pending') as String,
            );
          }).toList(),
        );
  }

  /// Owner approves a pending trainer request: creates trainer + phone_index and deletes request.
  Future<void> approveTrainerRequest({
    required String gymId,
    required TrainerJoinRequest request,
  }) async {
    final trainerId = request.uid.isNotEmpty
        ? request.uid
        : 'tr_${DateTime.now().millisecondsSinceEpoch}';
    final batch = _db.batch();
    batch.set(
      _db.collection('phone_index').doc(request.phone),
      {
        'phone': request.phone,
        'role': 'trainer',
        'gymId': gymId,
        'uid': request.uid,
        'name': request.name,
        'updatedAt': FieldValue.serverTimestamp(),
      },
    );
    batch.set(
      _db.collection('gyms').doc(gymId).collection('trainers').doc(trainerId),
      {
        'id': trainerId,
        'name': request.name,
        'phone': request.phone,
        'specialty': 'Floor & Transformation Coach',
        'morningCheckInTime': 'Not Checked In',
        'isOnDuty': false,
        'commissionPercent': 50,
      },
    );
    batch.delete(
      _db
          .collection('gyms')
          .doc(gymId)
          .collection('trainer_requests')
          .doc(request.id),
    );
    await batch.commit();
  }

  Future<void> rejectTrainerRequest({
    required String gymId,
    required String requestId,
  }) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('trainer_requests')
        .doc(requestId)
        .delete();
  }

  GymTenant _parseGymDoc(String docId, Map<String, dynamic> d) {
    final rawCrowd = (d['activeCrowd'] as num?)?.toInt() ?? 0;
    var resolvedCrowdDate = (d['crowdDate'] ?? '') as String;
    if (resolvedCrowdDate.isEmpty && rawCrowd > 0) {
      final fallbackTs = d['updatedAt'] ?? d['createdAt'];
      resolvedCrowdDate = fallbackTs is Timestamp
          ? GymTenant.dateKeyFor(fallbackTs.toDate())
          : '1970-01-01';
    }
    return GymTenant(
      id: docId,
      name: (d['name'] ?? '') as String,
      area: (d['area'] ?? '') as String,
      headTrainer: (d['headTrainer'] ?? '') as String,
      gymAudience: GymTenant.normalizeAudience(d['gymAudience']),
      gymTimings: GymTenant.normalizeTimings(d['gymTimings']),
      brandColor: const Color(0xFFE5C158),
      activeCrowd: rawCrowd,
      crowdDate: resolvedCrowdDate,
      maxCapacity: (d['maxCapacity'] as num?)?.toInt() ?? 60,
      monthlyFee: (d['monthlyFee'] as num?)?.toInt() ?? 1500,
      ptFee: (d['ptFee'] as num?)?.toInt() ?? 6000,
      ptSplitExcludesBaseFee: (d['ptSplitExcludesBaseFee'] as bool?) ?? true,
      feePlans: GymFeePlan.decodeList(d['feePlans']),
      latitude: (d['latitude'] as num?)?.toDouble(),
      longitude: (d['longitude'] as num?)?.toDouble(),
      checkInRadiusMeters: (d['checkInRadiusMeters'] as num?)?.toInt() ?? 100,
      requireGpsCheckIn: (d['requireGpsCheckIn'] as bool?) ?? true,
      strictTrainerMode: (d['strictTrainerMode'] as bool?) ?? true,
      hourlyCheckIns: GymTenant.decodeHourlyCheckIns(d['hourlyCheckIns']),
      subscription: GymSubscription(
        plan: (d['subscriptionPlan'] as String?) ?? 'trial',
        startedAtMs: (d['subscriptionStartedAtMs'] as num?)?.toInt() ?? 0,
        expiresAtMs: (d['subscriptionExpiresAtMs'] as num?)?.toInt() ?? 0,
        setupFeePaid: (d['setupFeePaid'] as bool?) ?? false,
        lastPaidAmountInr: (d['lastPaidAmountInr'] as num?)?.toInt() ?? 0,
        lastPaymentRef: (d['lastPaymentRef'] as String?) ?? '',
        lastPaymentMode: (d['lastPaymentMode'] as String?) ?? '',
        gstNumber: (d['gstNumber'] as String?) ?? '',
      ),
    );
  }

  Stream<GymTenant?> watchGym(String gymId) {
    return _db.collection('gyms').doc(gymId).snapshots().map((doc) {
      if (!doc.exists || doc.data() == null) return null;
      return _parseGymDoc(doc.id, doc.data()!);
    });
  }

  /// Loads all gym branches owned by the signed-in owner (`ownerUid`).
  Future<List<GymTenant>> fetchOwnedGyms() async {
    final uid = _auth.currentUser?.uid ?? '';
    if (uid.isEmpty) return const [];
    try {
      final snap = await _db
          .collection('gyms')
          .where('ownerUid', isEqualTo: uid)
          .get();
      return snap.docs.map((doc) => _parseGymDoc(doc.id, doc.data())).toList();
    } catch (e) {
      debugPrint('[FIRESTORE][fetchOwnedGyms ERROR] $e');
      return const [];
    }
  }

  /// Creates an additional gym branch under the signed-in owner without
  /// modifying their primary `phone_index` document.
  Future<GymTenant> createAdditionalGymBranch({
    required String gymName,
    required String area,
    required String ownerName,
    String gymAudience = 'Unisex',
    String gymTimings = GymTenant.defaultTimings,
    int monthlyFee = 1500,
    int ptFee = 5000,
    int maxCapacity = 60,
    List<GymFeePlan> feePlans = const [],
    double? latitude,
    double? longitude,
    int checkInRadiusMeters = 100,
    bool requireGpsCheckIn = false,
    bool ptSplitExcludesBaseFee = true,
    bool strictTrainerMode = true,
  }) async {
    final slug = gymName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final shortTs = (nowMs % 100000).toString();
    final gymId = '${slug.isEmpty ? 'gym' : slug}_$shortTs';
    final uid = _auth.currentUser?.uid ?? '';
    final effectivePlans = feePlans.isNotEmpty
        ? feePlans
        : GymFeePlan.defaultPlans(
            monthlyFee: monthlyFee,
            ptFee: ptFee,
          );
    final trialExpiresMs = nowMs +
        const Duration(days: GymSubscription.trialDurationDays).inMilliseconds;
    final cleanOwner =
        ownerName.trim().isEmpty ? 'Owner' : ownerName.trim();
    final normalizedAudience = GymTenant.normalizeAudience(gymAudience);
    final normalizedTimings = GymTenant.normalizeTimings(gymTimings);

    final payload = <String, dynamic>{
      'id': gymId,
      'name': gymName.trim(),
      'area': area.trim(),
      'headTrainer': cleanOwner,
      'gymAudience': normalizedAudience,
      'gymTimings': normalizedTimings,
      'monthlyFee': monthlyFee,
      'ptFee': ptFee,
      'feePlans': effectivePlans.map((p) => p.toJson()).toList(),
      'activeCrowd': 0,
      'crowdDate': GymTenant.dateKeyFor(),
      'maxCapacity': maxCapacity,
      'checkInRadiusMeters': checkInRadiusMeters,
      'requireGpsCheckIn': requireGpsCheckIn,
      'ptSplitExcludesBaseFee': ptSplitExcludesBaseFee,
      'strictTrainerMode': strictTrainerMode,
      'subscriptionPlan': 'trial',
      'subscriptionStartedAtMs': nowMs,
      'subscriptionExpiresAtMs': trialExpiresMs,
      'setupFeePaid': false,
      'ownerUid': uid,
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (latitude != null && longitude != null) {
      payload['latitude'] = latitude;
      payload['longitude'] = longitude;
    }

    await _db.collection('gyms').doc(gymId).set(payload);

    return GymTenant(
      id: gymId,
      name: gymName.trim(),
      area: area.trim(),
      headTrainer: cleanOwner,
      gymAudience: normalizedAudience,
      gymTimings: normalizedTimings,
      brandColor: const Color(0xFFE5C158),
      activeCrowd: 0,
      crowdDate: GymTenant.dateKeyFor(),
      maxCapacity: maxCapacity,
      monthlyFee: monthlyFee,
      ptFee: ptFee,
      ptSplitExcludesBaseFee: ptSplitExcludesBaseFee,
      feePlans: effectivePlans,
      latitude: latitude,
      longitude: longitude,
      checkInRadiusMeters: checkInRadiusMeters,
      requireGpsCheckIn: requireGpsCheckIn,
      strictTrainerMode: strictTrainerMode,
      subscription: GymSubscription(
        plan: 'trial',
        startedAtMs: nowMs,
        expiresAtMs: trialExpiresMs,
      ),
    );
  }

  /// Fetches live member & trainer counts for a specific branch before deletion.
  Future<({int memberCount, int trainerCount})> fetchBranchRecordCounts(
    String gymId,
  ) async {
    if (gymId.isEmpty) return (memberCount: 0, trainerCount: 0);
    final gymRef = _db.collection('gyms').doc(gymId);
    final results = await Future.wait([
      gymRef.collection('members').get(),
      gymRef.collection('trainers').get(),
    ]);
    return (
      memberCount: results[0].docs.length,
      trainerCount: results[1].docs.length,
    );
  }

  /// Safely deletes an unpaid/expired gym branch:
  /// 1. Unlinks trainer/member `phone_index` entries belonging to [gymId]
  /// 2. Deletes all subcollection docs while `gyms/{gymId}` still exists
  ///    (satisfying `isGymOwner(gymId)` security rules)
  /// 3. Repoints `phone_index/{ownerPhone}.gymId` to [fallbackGymId] if needed
  /// 4. Deletes `gyms/{gymId}` last.
  Future<void> deleteGymBranch({
    required String gymId,
    required String fallbackGymId,
    required String ownerPhone,
  }) async {
    if (gymId.isEmpty || fallbackGymId.isEmpty || gymId == fallbackGymId) {
      return;
    }
    final gymRef = _db.collection('gyms').doc(gymId);

    // 1. Clean up member & trainer phone_index lookups belonging to this branch
    final membersSnap = await gymRef.collection('members').get();
    final trainersSnap = await gymRef.collection('trainers').get();
    final candidatePhones = <String>{
      for (final d in membersSnap.docs)
        (d.data()['phone'] ?? '').toString().trim(),
      for (final d in trainersSnap.docs)
        (d.data()['phone'] ?? '').toString().trim(),
    }..removeWhere((p) => p.isEmpty || p == ownerPhone.trim());

    for (final phone in candidatePhones) {
      try {
        final pRef = _db.collection('phone_index').doc(phone);
        final pSnap = await pRef.get();
        if (pSnap.exists &&
            pSnap.data()?['gymId'] == gymId &&
            (pSnap.data()?['role'] == 'member' ||
                pSnap.data()?['role'] == 'trainer')) {
          await pRef.delete();
        }
      } catch (e) {
        debugPrint('[FIRESTORE][deleteGymBranch phone_index cleanup] $e');
      }
    }

    // 2. Delete all subcollection docs under gyms/{gymId}
    const subcollections = [
      'members',
      'trainers',
      'enquiries',
      'invites',
      'machines',
      'meals',
      'missing',
      'trainer_requests',
      'removed_logs',
      'trainer_attendance',
    ];
    for (final subName in subcollections) {
      try {
        final snap = await gymRef.collection(subName).get();
        if (snap.docs.isEmpty) continue;
        var batch = _db.batch();
        var count = 0;
        for (final doc in snap.docs) {
          batch.delete(doc.reference);
          count++;
          if (count >= 400) {
            await batch.commit();
            batch = _db.batch();
            count = 0;
          }
        }
        if (count > 0) {
          await batch.commit();
        }
      } catch (e) {
        debugPrint('[FIRESTORE][deleteGymBranch sub=$subName] $e');
      }
    }

    // 3. Repoint owner's primary phone_index.gymId if it pointed to deleted gymId
    final cleanOwnerPhone = ownerPhone.trim();
    if (cleanOwnerPhone.isNotEmpty) {
      try {
        final ownerRef = _db.collection('phone_index').doc(cleanOwnerPhone);
        final ownerSnap = await ownerRef.get();
        if (ownerSnap.exists &&
            ownerSnap.data()?['role'] == 'owner' &&
            ownerSnap.data()?['gymId'] == gymId) {
          await ownerRef.update({
            'gymId': fallbackGymId,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      } catch (e) {
        debugPrint('[FIRESTORE][deleteGymBranch repoint owner phone_index] $e');
      }
    }

    // 4. Delete the gym tenant document itself last
    await gymRef.delete();
  }

  Stream<GymMember?> watchMemberByPhone(String gymId, String phone) async* {
    final query = _db
        .collection('gyms')
        .doc(gymId)
        .collection('members')
        .where('phone', isEqualTo: phone);

    GymMember? pickNewest(QuerySnapshot<Map<String, dynamic>> snap) {
      if (snap.docs.isEmpty) return null;
      final list = snap.docs
          .map((doc) => _parseMemberDoc(doc.id, doc.data()))
          .toList();
      return GymMember.sortNewestJoinedFirst(list).first;
    }

    try {
      final fresh = await query.get(const GetOptions(source: Source.server));
      yield pickNewest(fresh);
    } catch (_) {}

    yield* query
        .snapshots(includeMetadataChanges: true)
        .where((snap) => !snap.metadata.isFromCache)
        .map(pickNewest);
  }

  DateTime? _extractRecordTime(String docId, Map<String, dynamic> d) {
    final created = d['createdAt'];
    if (created is Timestamp) return created.toDate().toLocal();
    final epochMatch = RegExp(r'_(\d{10,15})$').firstMatch(docId);
    if (epochMatch != null) {
      final ms = int.tryParse(epochMatch.group(1)!);
      if (ms != null) {
        return DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
      }
    }
    return null;
  }

  String _resolveRealTimeLabel(
    String raw,
    String docId,
    Map<String, dynamic> d,
  ) {
    final trimmed = raw.trim();
    final lower = trimmed.toLowerCase();
    if (trimmed.isEmpty ||
        lower == 'just now' ||
        lower == 'converted today' ||
        lower == 'today') {
      final dt = _extractRecordTime(docId, d);
      if (dt != null) return GymMember.formatDateTimeLabel(dt);
    }
    return trimmed;
  }

  String _resolveRealExpiryLabel(
    String raw,
    int daysLeft,
    String docId,
    Map<String, dynamic> d,
  ) {
    final trimmed = raw.trim();
    final fromTodayMatch =
        RegExp(r'^(\d+)d\s+from\s+today$', caseSensitive: false)
            .firstMatch(trimmed);
    if (fromTodayMatch != null || trimmed.isEmpty) {
      final days = fromTodayMatch != null
          ? (int.tryParse(fromTodayMatch.group(1)!) ?? daysLeft)
          : daysLeft;
      final base = _extractRecordTime(docId, d) ?? DateTime.now();
      final baseDay = DateTime(base.year, base.month, base.day);
      return GymMember.formatDateLabel(baseDay.add(Duration(days: days)));
    }
    return trimmed;
  }

  GymMember _parseMemberDoc(String docId, Map<String, dynamic> d) {
    final storedDaysLeft = (d['daysLeft'] as num?)?.toInt() ?? 0;
    final createdDt = _extractRecordTime(docId, d);
    final resolvedJoined = _resolveRealTimeLabel(
      (d['joinedDate'] ?? '') as String,
      docId,
      d,
    );
    final resolvedExpiry = _resolveRealExpiryLabel(
      (d['expiryDate'] ?? '') as String,
      storedDaysLeft,
      docId,
      d,
    );
    final liveDaysLeft = GymMember.computeDynamicDaysLeft(
      expiryDate: resolvedExpiry,
      joinedDate: resolvedJoined,
      storedDaysLeft: storedDaysLeft,
      recordCreatedAt: createdDt,
    );
    return GymMember(
      id: docId,
      name: GymMember.capitalizeName((d['name'] ?? '') as String),
      gender: (d['gender'] ?? '') as String,
      phone: (d['phone'] ?? '') as String,
      planTitle: (d['planTitle'] ?? '') as String,
      feePaid: (d['feePaid'] as num?)?.toInt() ?? 0,
      ptFeePaid: (d['ptFeePaid'] as num?)?.toInt() ?? 0,
      dueAmount: (d['dueAmount'] as num?)?.toInt() ?? 0,
      joinedDate: resolvedJoined,
      expiryDate: resolvedExpiry,
      daysLeft: liveDaysLeft,
      assignedTrainer: (d['assignedTrainer'] as String?)?.isEmpty ?? true
          ? null
          : d['assignedTrainer'] as String,
      isPtClient: (d['isPtClient'] ?? false) as bool,
      addedByTrainer: (d['addedByTrainer'] ?? '') as String,
      currentWeightKg: (d['currentWeightKg'] as num?)?.toDouble() ?? 70.0,
      paymentMode: (d['paymentMode'] ?? 'Cash') as String,
      paymentReference: (d['paymentReference'] ?? '') as String,
      paymentProofBase64: (d['paymentProofBase64'] ?? '') as String,
      isInFloor: (d['isInFloor'] ?? false) as bool,
      floorCheckInTime: (d['floorCheckInTime'] ?? '') as String,
      totalVisits: (d['totalVisits'] as num?)?.toInt() ?? 0,
    );
  }

  Future<void> submitMealSnap({
    required String gymId,
    required MealReviewItem meal,
    required String memberPhone,
  }) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('meals')
        .doc(meal.id)
        .set({
      'id': meal.id,
      'memberName': meal.memberName,
      'timeLabel': meal.timeLabel,
      'mealDescription': meal.mealDescription,
      'macros': meal.macros,
      'trainerFeedback': meal.trainerFeedback,
      'memberPhone': memberPhone,
    });
  }

  Future<void> incrementGymCrowd(
    String gymId,
    int nextCrowd, {
    List<int>? hourlyCheckIns,
    String? crowdDate,
  }) async {
    await _db.collection('gyms').doc(gymId).update({
      'activeCrowd': nextCrowd,
      'crowdDate': crowdDate ?? GymTenant.dateKeyFor(),
      if (hourlyCheckIns != null && hourlyCheckIns.length == 24)
        'hourlyCheckIns': hourlyCheckIns,
    });
  }

  Stream<List<GymMember>> watchMembers(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('members')
        .snapshots()
        .map(
          (snap) => GymMember.sortNewestJoinedFirst(
            snap.docs
                .map((doc) => _parseMemberDoc(doc.id, doc.data()))
                .toList(),
          ),
        );
  }

  Future<void> updateMemberFloorStatus({
    required String gymId,
    required String memberId,
    required bool isInFloor,
    required String floorCheckInTime,
    int? totalVisits,
  }) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('members')
        .doc(memberId)
        .update({
      'isInFloor': isInFloor,
      'floorCheckInTime': floorCheckInTime,
      'totalVisits': ?totalVisits,
    });
  }

  Future<void> clearMembersFloorStatus(
    String gymId,
    List<String> memberIds,
  ) async {
    if (memberIds.isEmpty) return;
    final batch = _db.batch();
    for (final id in memberIds) {
      batch.update(
        _db.collection('gyms').doc(gymId).collection('members').doc(id),
        {'isInFloor': false},
      );
    }
    await batch.commit();
  }

  Stream<List<TrainerProfile>> watchTrainers(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('trainers')
        .snapshots()
        .map(
          (snap) => snap.docs.map((doc) {
            final d = doc.data();
            return TrainerProfile(
              id: doc.id,
              name: (d['name'] ?? '') as String,
              phone: (d['phone'] ?? '') as String,
              specialty: (d['specialty'] ?? '') as String,
              shiftSlot: (d['shiftSlot'] ?? 'Morning (6–10 AM)') as String,
              morningCheckInTime: (d['morningCheckInTime'] ?? '') as String,
              isOnDuty: (d['isOnDuty'] ?? false) as bool,
              commissionPercent:
                  (d['commissionPercent'] as num?)?.toInt() ?? 50,
            );
          }).toList(),
        );
  }

  Stream<List<WalkInEnquiry>> watchEnquiries(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('enquiries')
        .snapshots()
        .map(
          (snap) => snap.docs.map((doc) {
            final d = doc.data();
            return WalkInEnquiry(
              id: doc.id,
              name: GymMember.capitalizeName((d['name'] ?? '') as String),
              phone: (d['phone'] ?? '') as String,
              interestedPlan: (d['interestedPlan'] ?? '') as String,
              loggedByTrainer: (d['loggedByTrainer'] ?? '') as String,
              timeLabel: _resolveRealTimeLabel(
                (d['timeLabel'] ?? '') as String,
                doc.id,
                d,
              ),
              converted: (d['converted'] ?? false) as bool,
            );
          }).toList(),
        );
  }

  Stream<List<MachineGuide>> watchMachines(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('machines')
        .snapshots()
        .map(
          (snap) => snap.docs.map((doc) {
            final d = doc.data();
            final rawExercises = d['exercises'];
            final parsedExercises = rawExercises is List
                ? rawExercises
                    .map(MachineExercise.fromDynamic)
                    .whereType<MachineExercise>()
                    .toList()
                : const <MachineExercise>[];
            return MachineGuide(
              code: (d['code'] ?? doc.id) as String,
              name: (d['name'] ?? '') as String,
              muscle: (d['muscle'] ?? '') as String,
              mistakeTip: (d['mistakeTip'] ?? '') as String,
              videoUrl: (d['videoUrl'] ?? '') as String,
              trainerName: (d['trainerName'] ?? '') as String,
              exercises: parsedExercises,
            );
          }).toList(),
        );
  }

  Stream<List<GymClass>> watchGymClasses(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('classes')
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => GymClass.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  Stream<List<GymAnnouncement>> watchGymAnnouncements(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('announcements')
        .orderBy('createdAtMs', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => GymAnnouncement.fromMap(doc.id, doc.data()))
              .toList(),
        );
  }

  Stream<List<MealReviewItem>> watchMeals(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('meals')
        .snapshots()
        .map(
          (snap) => snap.docs.map((doc) {
            final d = doc.data();
            return MealReviewItem(
              id: doc.id,
              memberName: (d['memberName'] ?? '') as String,
              timeLabel: _resolveRealTimeLabel(
                (d['timeLabel'] ?? '') as String,
                doc.id,
                d,
              ),
              mealDescription: (d['mealDescription'] ?? '') as String,
              macros: (d['macros'] ?? '') as String,
              trainerFeedback: (d['trainerFeedback'] ?? '') as String,
            );
          }).toList(),
        );
  }

  Stream<List<MissingMember>> watchMissingMembers(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('missing')
        .snapshots()
        .map(
          (snap) => snap.docs.map((d) {
            final data = d.data();
            return MissingMember(
              id: d.id,
              name: (data['name'] ?? '') as String,
              daysMissing: (data['daysMissing'] as num?)?.toInt() ?? 5,
              planName: (data['planName'] ?? '') as String,
              lastMuscleTrained: (data['lastMuscleTrained'] ?? '') as String,
              contacted: (data['contacted'] ?? false) as bool,
            );
          }).toList(),
        );
  }

  Future<void> markMissingMemberContacted(
    String gymId,
    String missingId,
  ) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('missing')
        .doc(missingId)
        .update({'contacted': true});
  }

  /// Ensures default gym data exists in Firestore under `gyms/{gym.id}`
  /// so first-time logins have live cloud records ready to read and update.
  Future<void> seedGymIfEmpty({
    required GymTenant gym,
    required List<TrainerProfile> trainers,
    required List<GymMember> members,
    required List<WalkInEnquiry> enquiries,
    required List<MachineGuide> machines,
    required List<MealReviewItem> meals,
  }) async {
    final gymRef = _db.collection('gyms').doc(gym.id);
    final doc = await gymRef.get();
    if (doc.exists) return;

    final batch = _db.batch();
    batch.set(gymRef, {
      'id': gym.id,
      'name': gym.name,
      'area': gym.area,
      'headTrainer': gym.headTrainer,
      'activeCrowd': gym.activeCrowd,
      'crowdDate': gym.crowdDate.isNotEmpty
          ? gym.crowdDate
          : GymTenant.dateKeyFor(),
      'maxCapacity': gym.maxCapacity,
      'monthlyFee': gym.monthlyFee,
      'ptFee': gym.ptFee,
      'ownerUid': _auth.currentUser?.uid ?? '',
      'createdAt': FieldValue.serverTimestamp(),
    });

    for (final t in trainers) {
      batch.set(gymRef.collection('trainers').doc(t.id), {
        'id': t.id,
        'name': t.name,
        'specialty': t.specialty,
        'morningCheckInTime': t.morningCheckInTime,
        'isOnDuty': t.isOnDuty,
        'commissionPercent': t.commissionPercent,
      });
    }

    for (final m in members) {
      batch.set(gymRef.collection('members').doc(m.id), {
        'id': m.id,
        'name': m.name,
        'gender': m.gender,
        'phone': m.phone,
        'planTitle': m.planTitle,
        'feePaid': m.feePaid,
        'joinedDate': m.joinedDate,
        'expiryDate': m.expiryDate,
        'daysLeft': m.daysLeft,
        'assignedTrainer': m.assignedTrainer ?? '',
        'isPtClient': m.isPtClient,
        'addedByTrainer': m.addedByTrainer,
        'currentWeightKg': m.currentWeightKg,
      });
    }

    for (final e in enquiries) {
      batch.set(gymRef.collection('enquiries').doc(e.id), {
        'id': e.id,
        'name': e.name,
        'phone': e.phone,
        'interestedPlan': e.interestedPlan,
        'loggedByTrainer': e.loggedByTrainer,
        'timeLabel': e.timeLabel,
        'converted': e.converted,
      });
    }

    for (final g in machines) {
      batch.set(gymRef.collection('machines').doc(g.code), {
        'code': g.code,
        'name': g.name,
        'muscle': g.muscle,
        'mistakeTip': g.mistakeTip,
      });
    }

    for (final meal in meals) {
      batch.set(gymRef.collection('meals').doc(meal.id), {
        'id': meal.id,
        'memberName': meal.memberName,
        'timeLabel': meal.timeLabel,
        'mealDescription': meal.mealDescription,
        'macros': meal.macros,
        'trainerFeedback': meal.trainerFeedback,
      });
    }

    await batch.commit();
  }

  Stream<List<RemovedRecord>> watchRemovedLogs(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('removed_logs')
        .orderBy('removedAt', descending: true)
        .snapshots()
        .map(
          (snap) => snap.docs.map((doc) {
            final d = doc.data();
            return RemovedRecord(
              id: doc.id,
              type: (d['type'] ?? 'member') as String,
              name: (d['name'] ?? '') as String,
              phone: (d['phone'] ?? '') as String,
              details: (d['details'] ?? '') as String,
            );
          }).toList(),
        );
  }

  Future<void> removeTrainerFromGym({
    required String gymId,
    required String trainerId,
    required String phone,
    required String name,
    String details = 'Floor Trainer',
  }) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('trainers')
        .doc(trainerId)
        .delete();
    final trimmedPhone = phone.trim();
    if (trimmedPhone.isNotEmpty) {
      final phoneRef = _db.collection('phone_index').doc(trimmedPhone);
      final snap = await phoneRef.get();
      if (snap.exists && snap.data()?['role'] == 'trainer') {
        await phoneRef.delete();
      }
    }
    final logId = 'rem_${DateTime.now().millisecondsSinceEpoch}';
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('removed_logs')
        .doc(logId)
        .set({
      'id': logId,
      'type': 'trainer',
      'name': name,
      'phone': trimmedPhone,
      'details': details,
      'removedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> removeMemberFromGym({
    required String gymId,
    required String memberId,
    required String phone,
    required String name,
    String details = 'Gym Member',
  }) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('members')
        .doc(memberId)
        .delete();
    final trimmedPhone = phone.trim();
    if (trimmedPhone.isNotEmpty) {
      final phoneRef = _db.collection('phone_index').doc(trimmedPhone);
      final snap = await phoneRef.get();
      if (snap.exists && snap.data()?['role'] == 'member') {
        await phoneRef.delete();
      }
    }
    final logId = 'rem_${DateTime.now().millisecondsSinceEpoch}';
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('removed_logs')
        .doc(logId)
        .set({
      'id': logId,
      'type': 'member',
      'name': name,
      'phone': trimmedPhone,
      'details': details,
      'removedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> addMember(String gymId, GymMember member) async {
    final capitalizedName = GymMember.capitalizeName(member.name);
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('members')
        .doc(member.id)
        .set({
      'id': member.id,
      'name': capitalizedName,
      'gender': member.gender,
      'phone': member.phone,
      'planTitle': member.planTitle,
      'feePaid': member.feePaid,
      if (member.ptFeePaid > 0) 'ptFeePaid': member.ptFeePaid,
      'dueAmount': member.dueAmount,
      'joinedDate': member.joinedDate,
      'expiryDate': member.expiryDate,
      'daysLeft': member.daysLeft,
      'assignedTrainer': member.assignedTrainer ?? '',
      'isPtClient': member.isPtClient,
      'addedByTrainer': member.addedByTrainer,
      'currentWeightKg': member.currentWeightKg,
      'paymentMode': member.paymentMode,
      'paymentReference': member.paymentReference,
      'paymentProofBase64': member.paymentProofBase64,
      'createdAt': FieldValue.serverTimestamp(),
    });
    if (member.phone.trim().isNotEmpty) {
      await registerPhoneLookup(
        phone: member.phone.trim(),
        role: 'member',
        gymId: gymId,
        name: capitalizedName,
      );
    }
  }

  Future<void> addEnquiry(String gymId, WalkInEnquiry enquiry) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('enquiries')
        .doc(enquiry.id)
        .set({
      'id': enquiry.id,
      'name': GymMember.capitalizeName(enquiry.name),
      'phone': enquiry.phone,
      'interestedPlan': enquiry.interestedPlan,
      'loggedByTrainer': enquiry.loggedByTrainer,
      'timeLabel': enquiry.timeLabel,
      'converted': enquiry.converted,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> markEnquiryConverted(String gymId, String enquiryId) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('enquiries')
        .doc(enquiryId)
        .update({'converted': true});
  }

  Future<void> markTrainerDuty(
    String gymId,
    String trainerId,
    String checkInTime,
  ) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('trainers')
        .doc(trainerId)
        .update({
      'isOnDuty': true,
      'morningCheckInTime': checkInTime,
    });
  }

  TrainerAttendanceLog _parseTrainerAttendanceDoc(
    String docId,
    Map<String, dynamic> d,
  ) {
    return TrainerAttendanceLog(
      id: (d['id'] ?? docId) as String,
      trainerId: (d['trainerId'] ?? '') as String,
      trainerName: (d['trainerName'] ?? '') as String,
      trainerPhone: (d['trainerPhone'] ?? '') as String,
      dateKey: (d['dateKey'] ?? '') as String,
      timeLabel: _resolveRealTimeLabel(
        (d['timeLabel'] ?? '') as String,
        docId,
        d,
      ),
      eventType: (d['eventType'] ?? 'duty_checkin') as String,
      timestampMs: (d['timestampMs'] as num?)?.toInt() ?? 0,
    );
  }

  Stream<List<TrainerAttendanceLog>> watchTrainerAttendanceLogs(String gymId) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('trainer_attendance')
        .orderBy('timestampMs', descending: true)
        .limit(300)
        .snapshots()
        .map(
          (snap) => snap.docs
              .map((doc) => _parseTrainerAttendanceDoc(doc.id, doc.data()))
              .toList(),
        );
  }

  /// Streams only the signed-in trainer's own attendance & login history.
  ///
  /// Uses a single-field equality filter on `trainerPhone` (matching
  /// `firestore.rules` trainer read authorization without requiring a manual
  /// composite index) and sorts newest-first in memory.
  Stream<List<TrainerAttendanceLog>> watchSingleTrainerAttendanceLogs(
    String gymId,
    String trainerPhone,
  ) {
    return _db
        .collection('gyms')
        .doc(gymId)
        .collection('trainer_attendance')
        .where('trainerPhone', isEqualTo: trainerPhone)
        .limit(300)
        .snapshots()
        .map((snap) {
      final list = snap.docs
          .map((doc) => _parseTrainerAttendanceDoc(doc.id, doc.data()))
          .toList()
        ..sort((a, b) => b.timestampMs.compareTo(a.timestampMs));
      return list;
    });
  }

  Future<void> addTrainerAttendanceLog(
    String gymId,
    TrainerAttendanceLog log,
  ) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('trainer_attendance')
        .doc(log.id)
        .set({
      'id': log.id,
      'trainerId': log.trainerId,
      'trainerName': log.trainerName,
      'trainerPhone': log.trainerPhone,
      'dateKey': log.dateKey,
      'timeLabel': log.timeLabel,
      'eventType': log.eventType,
      'timestampMs': log.timestampMs,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> recordTrainerLogin({
    required String gymId,
    required String phone,
    String fallbackName = '',
  }) async {
    if (gymId.isEmpty || phone.isEmpty) return;
    var trainerId = _auth.currentUser?.uid ?? phone;
    var trainerName = fallbackName.trim().isEmpty ? 'Trainer' : fallbackName.trim();
    try {
      final snap = await _db
          .collection('gyms')
          .doc(gymId)
          .collection('trainers')
          .where('phone', isEqualTo: phone)
          .limit(1)
          .get();
      if (snap.docs.isNotEmpty) {
        final doc = snap.docs.first;
        trainerId = doc.id;
        final docName = (doc.data()['name'] ?? '').toString().trim();
        if (docName.isNotEmpty) {
          trainerName = docName;
        }
      }
    } catch (_) {}

    final log = TrainerAttendanceLog.fromDateTime(
      trainerId: trainerId,
      trainerName: trainerName,
      trainerPhone: phone,
      eventType: 'login',
    );
    await addTrainerAttendanceLog(gymId, log);
  }

  Future<void> updateMemberWeight(
    String gymId,
    String memberId,
    double newWeightKg,
  ) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('members')
        .doc(memberId)
        .update({'currentWeightKg': newWeightKg});
  }

  Future<void> collectMemberDue(
    String gymId,
    String memberId,
    int newFeePaid,
  ) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('members')
        .doc(memberId)
        .update({
      'feePaid': newFeePaid,
      'dueAmount': 0,
    });
  }

  /// Updates an existing member's profile details and keeps `phone_index` in sync.
  Future<void> updateMemberDetails({
    required String gymId,
    required String oldPhone,
    required GymMember updatedMember,
  }) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('members')
        .doc(updatedMember.id)
        .update({
      'name': updatedMember.name,
      'gender': updatedMember.gender,
      'phone': updatedMember.phone,
      'isPtClient': updatedMember.isPtClient,
      'assignedTrainer': updatedMember.assignedTrainer ?? '',
      'currentWeightKg': updatedMember.currentWeightKg,
    });

    final prevPhone = oldPhone.trim();
    final nextPhone = updatedMember.phone.trim();
    try {
      if (prevPhone.isNotEmpty && prevPhone != nextPhone) {
        final oldDoc = await _db.collection('phone_index').doc(prevPhone).get();
        if (oldDoc.exists &&
            oldDoc.data()?['gymId'] == gymId &&
            oldDoc.data()?['role'] == 'member') {
          await _db.collection('phone_index').doc(prevPhone).delete();
        }
      }
      if (nextPhone.isNotEmpty) {
        final nextDoc =
            await _db.collection('phone_index').doc(nextPhone).get();
        if (!nextDoc.exists) {
          await _db.collection('phone_index').doc(nextPhone).set({
            'phone': nextPhone,
            'role': 'member',
            'gymId': gymId,
            'uid': '',
            'name': updatedMember.name,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } else if (nextDoc.data()?['gymId'] == gymId &&
            nextDoc.data()?['role'] == 'member') {
          await _db.collection('phone_index').doc(nextPhone).update({
            'name': updatedMember.name,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        }
      }
    } catch (e) {
      debugPrint('[FIRESTORE][updateMemberDetails phone_index sync] $e');
    }
  }

  /// Renews an existing member's plan cycle and payment proof without duplicating the doc.
  Future<void> renewMember(String gymId, GymMember member) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('members')
        .doc(member.id)
        .update({
      'planTitle': member.planTitle,
      'feePaid': member.feePaid,
      if (member.ptFeePaid > 0) 'ptFeePaid': member.ptFeePaid,
      'dueAmount': member.dueAmount,
      'joinedDate': member.joinedDate,
      'expiryDate': member.expiryDate,
      'daysLeft': member.daysLeft,
      'assignedTrainer': member.assignedTrainer ?? '',
      'isPtClient': member.isPtClient,
      'paymentMode': member.paymentMode,
      'paymentReference': member.paymentReference,
      'paymentProofBase64': member.paymentProofBase64,
    });
  }

  /// Updates trainer specialty, duty shift slot, and PT commission split.
  Future<void> updateTrainerDetails({
    required String gymId,
    required String trainerId,
    required String specialty,
    required String shiftSlot,
    required int commissionPercent,
  }) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('trainers')
        .doc(trainerId)
        .update({
      'specialty': specialty.trim(),
      'shiftSlot': shiftSlot.trim(),
      'commissionPercent': commissionPercent.clamp(0, 100),
    });
  }

  Future<void> addGymClass(String gymId, GymClass gymClass) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('classes')
        .doc(gymClass.id)
        .set(gymClass.toMap());
  }

  Future<void> updateGymClass(String gymId, GymClass gymClass) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('classes')
        .doc(gymClass.id)
        .set(gymClass.toMap());
  }

  Future<void> deleteGymClass(String gymId, String classId) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('classes')
        .doc(classId)
        .delete();
  }

  Future<void> addGymAnnouncement(
    String gymId,
    GymAnnouncement announcement,
  ) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('announcements')
        .doc(announcement.id)
        .set(announcement.toMap());
  }

  Future<void> updateGymAnnouncement(
    String gymId,
    GymAnnouncement announcement,
  ) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('announcements')
        .doc(announcement.id)
        .set(announcement.toMap());
  }

  Future<void> deleteGymAnnouncement(
    String gymId,
    String announcementId,
  ) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('announcements')
        .doc(announcementId)
        .delete();
  }

  Future<void> addMachineGuide(String gymId, MachineGuide guide) async {
    final payload = <String, dynamic>{
      'code': guide.code,
      'name': guide.name,
      'muscle': guide.muscle,
      'mistakeTip': guide.mistakeTip,
      'videoUrl': guide.videoUrl.trim(),
      'trainerName': guide.trainerName.trim(),
      if (guide.exercises.isNotEmpty)
        'exercises': guide.exercises.map((e) => e.toMap()).toList(),
    };
    final docRef = _db
        .collection('gyms')
        .doc(gymId)
        .collection('machines')
        .doc(guide.code);
    try {
      await docRef.set(payload);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' && payload.containsKey('exercises')) {
        final legacy = Map<String, dynamic>.from(payload)..remove('exercises');
        await docRef.set(legacy);
      } else {
        rethrow;
      }
    }
  }

  Future<void> updateMachineGuide(String gymId, MachineGuide guide) async {
    final payload = <String, dynamic>{
      'name': guide.name,
      'muscle': guide.muscle,
      'mistakeTip': guide.mistakeTip,
      'videoUrl': guide.videoUrl.trim(),
      'trainerName': guide.trainerName.trim(),
      if (guide.exercises.isNotEmpty)
        'exercises': guide.exercises.map((e) => e.toMap()).toList(),
    };
    final docRef = _db
        .collection('gyms')
        .doc(gymId)
        .collection('machines')
        .doc(guide.code);
    try {
      await docRef.update(payload);
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied' && payload.containsKey('exercises')) {
        final legacy = Map<String, dynamic>.from(payload)..remove('exercises');
        await docRef.update(legacy);
      } else {
        rethrow;
      }
    }
  }

  Future<void> clearMachineGuideVideo(String gymId, String code) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('machines')
        .doc(code)
        .update({
      'videoUrl': '',
      'trainerName': '',
    });
  }

  Future<void> deleteMachineGuide(String gymId, String code) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('machines')
        .doc(code)
        .delete();
  }

  Future<void> updateMealFeedback(
    String gymId,
    String mealId,
    String feedback,
  ) async {
    await _db
        .collection('gyms')
        .doc(gymId)
        .collection('meals')
        .doc(mealId)
        .update({'trainerFeedback': feedback});
  }

  Future<void> registerPhoneLookup({
    required String phone,
    required String role,
    required String gymId,
    String? name,
  }) async {
    debugPrint(
      '[FIRESTORE][registerPhoneLookup] phone=$phone role=$role gymId=$gymId',
    );
    final docRef = _db.collection('phone_index').doc(phone);
    try {
      final existing = await docRef.get();
      if (existing.exists) {
        debugPrint('[FIRESTORE][registerPhoneLookup] already exists for $phone');
        return;
      }
    } catch (e) {
      debugPrint(
        '[FIRESTORE][registerPhoneLookup pre-check ignored] $e',
      );
      // Non-existent phone_index doc may fail read rule; proceed to create.
    }
    await docRef.set({
      'phone': phone,
      'role': role,
      'gymId': gymId,
      'uid': _auth.currentUser?.uid ?? '',
      'name': name ?? '',
      'updatedAt': FieldValue.serverTimestamp(),
    });
    debugPrint('[FIRESTORE][registerPhoneLookup] created phone_index/$phone');
  }

  Future<List<MissingMember>> fetchMissingMembers(String gymId) async {
    final snap =
        await _db.collection('gyms').doc(gymId).collection('missing').get();
    return snap.docs.map((d) {
      final data = d.data();
      return MissingMember(
        id: d.id,
        name: (data['name'] ?? '') as String,
        daysMissing: (data['daysMissing'] ?? 5) as int,
        planName: (data['planName'] ?? '') as String,
        lastMuscleTrained: (data['lastMuscleTrained'] ?? '') as String,
        contacted: (data['contacted'] ?? false) as bool,
      );
    }).toList();
  }
}
