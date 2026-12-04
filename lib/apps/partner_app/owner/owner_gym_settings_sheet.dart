import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/services/gym_location_service.dart';
import '../../../domain/models/gym_fee_plan.dart';
import '../../../domain/models/gym_tenant.dart';
import '../../../shared_bloc/smart_gym_bloc.dart';
import '../../../shared_bloc/smart_gym_event.dart';
import '../../../shared_bloc/smart_gym_state.dart';
import '../shared/gym_fee_plans_editor.dart';
import '../shared/gym_timings_selector.dart';
import 'owner_delete_branch_dialog.dart';

/// Persists just the gym's coordinates & geofence radius directly to Firestore
/// (used by Day-1 quick pin actions outside the full settings sheet).
Future<String?> saveQuickGymLocation({
  required SmartGymBloc bloc,
  required double latitude,
  required double longitude,
  required int radiusMeters,
}) async {
  final gym = bloc.state.currentGym;
  final fs = bloc.firestoreService;
  if (fs != null && gym.id.isNotEmpty) {
    try {
      await fs
          .updateGymSettings(
            gymId: gym.id,
            name: gym.name,
            area: gym.area,
            monthlyFee: gym.monthlyFee,
            ptFee: gym.ptFee,
            maxCapacity: gym.maxCapacity,
            latitude: latitude,
            longitude: longitude,
            clearLocation: false,
            checkInRadiusMeters: radiusMeters,
            requireGpsCheckIn: true,
          )
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      return 'Could not reach database — turn on internet / Wi-Fi and try again.';
    } catch (e) {
      final diag = await fs.diagnoseGymWriteAccess(gym.id);
      return 'Failed to save location: $e ($diag)';
    }
  }
  bloc.add(
    SyncGymTenantEvent(
      gym.copyWith(
        latitude: latitude,
        longitude: longitude,
        checkInRadiusMeters: radiusMeters,
        requireGpsCheckIn: true,
      ),
    ),
  );
  return null;
}

/// Shared bottom sheet for Gym Profile, Fees, Floor Capacity & GPS/Map Lock
/// (also used with [isCreatingNewBranch] to launch a new studio branch with
/// complete fee structure and GPS/Map check-in lock).
void showOwnerGymSettingsSheet(
  BuildContext context,
  SmartGymState state, {
  bool isCreatingNewBranch = false,
}) {
  final bloc = context.read<SmartGymBloc>();
  final messenger = ScaffoldMessenger.of(context);
  final p = AppPalette.light;
  final gym = state.currentGym;
  final nameCtrl = TextEditingController(
    text: isCreatingNewBranch ? '' : gym.name,
  );
  final areaCtrl = TextEditingController(
    text: isCreatingNewBranch ? '' : gym.area,
  );
  final capCtrl = TextEditingController(
    text: isCreatingNewBranch ? '60' : gym.maxCapacity.toString(),
  );
  List<GymFeePlan> feePlans = List.of(gym.effectiveFeePlans);
  String gymAudience = isCreatingNewBranch ? 'Unisex' : gym.gymAudience;
  String gymTimings =
      isCreatingNewBranch ? GymTenant.defaultTimings : gym.gymTimings;
  double? pinnedLat = isCreatingNewBranch ? null : gym.latitude;
  double? pinnedLng = isCreatingNewBranch ? null : gym.longitude;
  bool clearPin = false;
  bool requireGps = isCreatingNewBranch ? true : gym.requireGpsCheckIn;
  bool ptSplitExcludesBaseFee =
      isCreatingNewBranch ? true : gym.ptSplitExcludesBaseFee;
  bool strictTrainerMode =
      isCreatingNewBranch ? true : gym.strictTrainerMode;
  int radiusMeters = isCreatingNewBranch ? 100 : gym.checkInRadiusMeters;
  bool fetchingGps = false;
  bool saving = false;
  String? gpsError;
  String? formError;
  final mapsLinkCtrl = TextEditingController();
  bool resolvingLink = false;
  String? linkStatusText;
  bool linkStatusIsError = false;
  bool showMapsGuide = false;
  const trainerTeal = AppTheme.trainerCyan;
  int resolveRequestId = 0;
  String? pinSource;
  bool editingLocation = false;

  InputDecoration fieldDecoration(String label, {IconData? icon}) =>
      InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          color: p.textSecondary,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
        prefixIcon: icon != null ? Icon(icon, color: p.gold, size: 18) : null,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        filled: true,
        fillColor: p.cardSubtle,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.gold),
        ),
      );

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: p.card,
    sheetAnimationStyle: const AnimationStyle(
      duration: Duration(milliseconds: 340),
      reverseDuration: Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    ),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (ctx) => AppTheme.ensureOwnerLight(
      context,
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          final isPinned = pinnedLat != null && pinnedLng != null;
          final keyboardInset = MediaQuery.of(ctx).viewInsets.bottom;
          final maxH = MediaQuery.of(ctx).size.height * 0.88;
          void clearFormError() {
            if (formError != null) {
              setModalState(() => formError = null);
            }
          }

          Future<void> resolveMapsLinkInput(String raw) async {
            final trimmed = raw.trim();
            if (trimmed.isEmpty) {
              setModalState(() {
                resolvingLink = false;
                linkStatusText =
                    'Nothing in clipboard yet. Open Google Maps -> Share -> Copy link first.';
                linkStatusIsError = true;
              });
              return;
            }

            final reqId = ++resolveRequestId;
            setModalState(() {
              resolvingLink = true;
              linkStatusText = null;
              linkStatusIsError = false;
              gpsError = null;
              formError = null;
            });

            final res = await GymLocationService.resolveCoordinatesFromInput(
              trimmed,
            );
            if (!ctx.mounted || reqId != resolveRequestId) return;

            if (!res.isSuccess) {
              setModalState(() {
                resolvingLink = false;
                linkStatusText =
                    res.error ?? 'Could not read that Google Maps link.';
                linkStatusIsError = true;
                showMapsGuide = true;
              });
              return;
            }

            setModalState(() {
              resolvingLink = false;
              pinnedLat = res.latitude;
              pinnedLng = res.longitude;
              pinSource = 'maps';
              editingLocation = false;
              clearPin = false;
              requireGps = true;
              linkStatusText =
                  'Locked via Maps: ${res.latitude!.toStringAsFixed(5)}, ${res.longitude!.toStringAsFixed(5)}';
              linkStatusIsError = false;
              gpsError = null;
              formError = null;
            });
          }

          void onMapsLinkChanged(String raw) {
            final text = raw.trim();
            if (text.isEmpty) {
              resolveRequestId++;
              setModalState(() {
                resolvingLink = false;
                linkStatusText = null;
                linkStatusIsError = false;
              });
              return;
            }
            final direct = GymLocationService.parseCoordinatePair(text);
            if (direct != null ||
                text.contains('http') ||
                text.contains('maps.')) {
              unawaited(resolveMapsLinkInput(text));
            } else {
              setModalState(() {
                linkStatusText =
                    'Paste a Google Maps share link (e.g. https://maps.app.goo.gl/...)';
                linkStatusIsError = false;
              });
            }
          }

          Future<void> pasteMapsLinkFromClipboard() async {
            HapticFeedback.selectionClick();
            final data = await Clipboard.getData(Clipboard.kTextPlain);
            final raw = (data?.text ?? '').trim();
            if (!ctx.mounted) return;
            if (raw.isEmpty) {
              setModalState(() {
                linkStatusText =
                    'Clipboard is empty. In Google Maps tap Share -> Copy link first.';
                linkStatusIsError = true;
                showMapsGuide = true;
              });
              return;
            }
            mapsLinkCtrl.value = TextEditingValue(
              text: raw,
              selection: TextSelection.collapsed(offset: raw.length),
            );
            await resolveMapsLinkInput(raw);
          }

          Future<void> openGoogleMapsForCoords() async {
            HapticFeedback.selectionClick();
            setModalState(() => gpsError = null);
            final rawQuery =
                '${nameCtrl.text.trim()} ${areaCtrl.text.trim()}'.trim();
            final encoded = Uri.encodeComponent(rawQuery);
            final candidates = <Uri>[
              if (defaultTargetPlatform == TargetPlatform.android)
                Uri.parse(
                  encoded.isEmpty ? 'geo:0,0' : 'geo:0,0?q=$encoded',
                ),
              if (defaultTargetPlatform == TargetPlatform.iOS)
                Uri.parse(
                  encoded.isEmpty
                      ? 'comgooglemaps://'
                      : 'comgooglemaps://?q=$encoded',
                ),
              Uri.parse(
                encoded.isEmpty
                    ? 'https://www.google.com/maps'
                    : 'https://www.google.com/maps/search/?api=1&query=$encoded',
              ),
            ];

            for (final uri in candidates) {
              try {
                final launched = await launchUrl(
                  uri,
                  mode: LaunchMode.externalApplication,
                );
                if (launched) return;
              } catch (_) {
                // Try next candidate
              }
            }

            try {
              final fallback = Uri.parse(
                encoded.isEmpty
                    ? 'https://www.google.com/maps'
                    : 'https://www.google.com/maps/search/?api=1&query=$encoded',
              );
              if (await launchUrl(fallback, mode: LaunchMode.platformDefault)) {
                return;
              }
            } catch (_) {
              // Handled below
            }

            if (ctx.mounted) {
              setModalState(() {
                gpsError = 'Could not open Google Maps on this device.';
              });
            }
          }

          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(bottom: keyboardInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxH),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                      child: Column(
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: p.border,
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
                                  color: p.gold.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  isCreatingNewBranch
                                      ? Icons.add_business_rounded
                                      : Icons.tune_rounded,
                                  color: p.gold,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isCreatingNewBranch
                                          ? 'Add New Gym Branch'
                                          : 'Gym Settings & Location Lock',
                                      style: TextStyle(
                                        color: p.textPrimary,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isCreatingNewBranch
                                          ? 'Branch profile, fee plans, capacity & GPS lock'
                                          : 'Fees, floor capacity & check-in geofence',
                                      style: TextStyle(
                                        color: p.textMuted,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                onPressed: () => Navigator.pop(ctx),
                                icon: Icon(
                                  Icons.close_rounded,
                                  color: p.textMuted,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Divider(color: p.divider, height: 1),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'GYM PROFILE & FEES',
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.3,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              key: isCreatingNewBranch
                                  ? const ValueKey('add_branch_name_input')
                                  : null,
                              controller: nameCtrl,
                              onChanged: (_) => clearFormError(),
                              style: TextStyle(
                                color: p.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: fieldDecoration(
                                'Gym Name',
                                icon: Icons.storefront_rounded,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TextField(
                              key: isCreatingNewBranch
                                  ? const ValueKey('add_branch_area_input')
                                  : null,
                              controller: areaCtrl,
                              onChanged: (_) => clearFormError(),
                              style: TextStyle(
                                color: p.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: fieldDecoration(
                                'Area & City',
                                icon: Icons.place_outlined,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Gym Audience',
                              style: TextStyle(
                                color: p.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 7),
                            Row(
                              children: GymTenant.audienceOptions
                                  .asMap()
                                  .entries
                                  .map((entry) {
                                final idx = entry.key;
                                final option = entry.value;
                                final selected = gymAudience == option;
                                return Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      right: idx ==
                                              GymTenant.audienceOptions.length -
                                                  1
                                          ? 0
                                          : 8,
                                    ),
                                    child: InkWell(
                                      key: ValueKey('settings_audience_$option'),
                                      borderRadius: BorderRadius.circular(11),
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        setModalState(() {
                                          gymAudience = option;
                                          formError = null;
                                        });
                                      },
                                      child: AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 160),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? const Color(0xFFFFF6E5)
                                              : p.cardSubtle,
                                          borderRadius:
                                              BorderRadius.circular(11),
                                          border: Border.all(
                                            color: selected ? p.gold : p.border,
                                            width: selected ? 1.8 : 1.0,
                                          ),
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            option,
                                            maxLines: 1,
                                            style: TextStyle(
                                              color: selected
                                                  ? p.gold
                                                  : p.textSecondary,
                                              fontSize: 12,
                                              fontWeight: selected
                                                  ? FontWeight.w900
                                                  : FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 12),
                            GymTimingsSelector(
                              keyPrefix: 'settings_timings',
                              value: gymTimings,
                              onChanged: (next) {
                                setModalState(() {
                                  gymTimings = next;
                                  formError = null;
                                });
                              },
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'MEMBERSHIP PLANS & FEE STRUCTURE',
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.3,
                              ),
                            ),
                            const SizedBox(height: 10),
                            GymFeePlansEditor(
                              plans: feePlans,
                              onChanged: (next) {
                                setModalState(() {
                                  feePlans = next;
                                  formError = null;
                                });
                              },
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: capCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              onChanged: (_) => clearFormError(),
                              style: TextStyle(
                                color: p.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                              decoration: fieldDecoration(
                                'Max Floor Capacity',
                                icon: Icons.groups_rounded,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: p.cardSubtle,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: ptSplitExcludesBaseFee
                                      ? p.gold.withValues(alpha: 0.45)
                                      : p.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Keep Base Fee 100% Owner',
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Apply trainer PT % only to coaching fee above base membership.',
                                          style: TextStyle(
                                            color: p.textMuted,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Switch.adaptive(
                                    key: const ValueKey(
                                        'settings_pt_base_fee_switch'),
                                    value: ptSplitExcludesBaseFee,
                                    activeThumbColor: p.gold,
                                    onChanged: (v) {
                                      HapticFeedback.selectionClick();
                                      setModalState(
                                          () => ptSplitExcludesBaseFee = v);
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: p.cardSubtle,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: strictTrainerMode
                                      ? p.gold.withValues(alpha: 0.45)
                                      : p.border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Strict Trainer Mode',
                                          style: TextStyle(
                                            color: p.textPrimary,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Require inside-gym GPS for Duty QR and isolate each trainer\'s PT clients.',
                                          style: TextStyle(
                                            color: p.textMuted,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Switch.adaptive(
                                    key: const ValueKey(
                                        'settings_strict_trainer_switch'),
                                    value: strictTrainerMode,
                                    activeThumbColor: p.gold,
                                    onChanged: (v) {
                                      HapticFeedback.selectionClick();
                                      setModalState(
                                          () => strictTrainerMode = v);
                                    },
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'INSIDE-GYM CHECK-IN LOCK (GPS OR MAPS LINK)',
                              style: TextStyle(
                                color: p.textMuted,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.3,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Builder(
                              builder: (_) {
                                final isGpsPinned =
                                    isPinned && pinSource == 'gps';
                                final isMapsPinned =
                                    isPinned && pinSource == 'maps';
                                final showTwoOptions =
                                    !isPinned || editingLocation;
                                final pinColor =
                                    isMapsPinned ? p.gold : trainerTeal;

                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (isPinned && !editingLocation) ...[
                                      Container(
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          color:
                                              pinColor.withValues(alpha: 0.08),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color: pinColor.withValues(
                                                alpha: 0.45),
                                            width: 1.5,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  width: 40,
                                                  height: 40,
                                                  decoration: BoxDecoration(
                                                    color: pinColor.withValues(
                                                        alpha: 0.14),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
                                                  ),
                                                  child: Icon(
                                                    Icons.verified_rounded,
                                                    color: pinColor,
                                                    size: 22,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        'Gym Location Added',
                                                        style: TextStyle(
                                                          color: p.textPrimary,
                                                          fontSize: 15,
                                                          fontWeight:
                                                              FontWeight.w900,
                                                        ),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        isMapsPinned
                                                            ? 'Locked via Google Maps Link'
                                                            : (isGpsPinned
                                                                ? 'Locked via Live Phone GPS'
                                                                : 'Locked for Inside-Gym Check-In'),
                                                        style: TextStyle(
                                                          color: pinColor,
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 12),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 9,
                                              ),
                                              decoration: BoxDecoration(
                                                color: p.bg,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border:
                                                    Border.all(color: p.border),
                                              ),
                                              child: Row(
                                                children: [
                                                  Icon(
                                                    Icons.location_on_rounded,
                                                    size: 16,
                                                    color: pinColor,
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      '${pinnedLat!.toStringAsFixed(5)}, ${pinnedLng!.toStringAsFixed(5)} • ${radiusMeters}m check-in range',
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: p.textSecondary,
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: OutlinedButton.icon(
                                                    key: const ValueKey(
                                                        'settings_edit_location_btn'),
                                                    style: OutlinedButton
                                                        .styleFrom(
                                                      foregroundColor: p.gold,
                                                      side: BorderSide(
                                                        color: p.gold
                                                            .withValues(
                                                                alpha: 0.5),
                                                      ),
                                                      shape:
                                                          RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(10),
                                                      ),
                                                    ),
                                                    onPressed: () {
                                                      HapticFeedback
                                                          .selectionClick();
                                                      setModalState(() {
                                                        editingLocation = true;
                                                        gpsError = null;
                                                        formError = null;
                                                      });
                                                    },
                                                    icon: const Icon(
                                                      Icons
                                                          .edit_location_alt_rounded,
                                                      size: 16,
                                                    ),
                                                    label: const Text(
                                                      'Edit',
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                OutlinedButton.icon(
                                                  key: const ValueKey(
                                                      'settings_clear_location_btn'),
                                                  style:
                                                      OutlinedButton.styleFrom(
                                                    foregroundColor: p.danger,
                                                    side: BorderSide(
                                                      color: p.danger
                                                          .withValues(
                                                              alpha: 0.45),
                                                    ),
                                                    shape:
                                                        RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                    ),
                                                  ),
                                                  onPressed: () {
                                                    resolveRequestId++;
                                                    setModalState(() {
                                                      pinnedLat = null;
                                                      pinnedLng = null;
                                                      pinSource = null;
                                                      editingLocation = false;
                                                      clearPin = true;
                                                      resolvingLink = false;
                                                      mapsLinkCtrl.clear();
                                                      linkStatusText = null;
                                                      linkStatusIsError = false;
                                                      gpsError = null;
                                                    });
                                                  },
                                                  icon: const Icon(
                                                    Icons
                                                        .delete_outline_rounded,
                                                    size: 16,
                                                  ),
                                                  label: const Text(
                                                    'Clear',
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ] else if (showTwoOptions) ...[
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'Pick one option to lock your gym location:',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          if (isPinned && editingLocation) ...[
                                            const SizedBox(width: 8),
                                            TextButton(
                                              style: TextButton.styleFrom(
                                                minimumSize: Size.zero,
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 4,
                                                ),
                                                tapTargetSize:
                                                    MaterialTapTargetSize
                                                        .shrinkWrap,
                                              ),
                                              onPressed: () => setModalState(
                                                () => editingLocation = false,
                                              ),
                                              child: Text(
                                                'Cancel',
                                                style: TextStyle(
                                                  color: p.gold,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 12),

                                      // OPTION 1: Live GPS (When standing inside the gym)
                                      Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color: p.bg,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: isGpsPinned
                                                ? trainerTeal
                                                : (!isPinned &&
                                                        requireGps &&
                                                        formError != null
                                                    ? p.danger
                                                        .withValues(alpha: 0.55)
                                                    : trainerTeal.withValues(
                                                        alpha: 0.35)),
                                            width: isGpsPinned ? 1.5 : 1,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Flexible(
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 7,
                                                      vertical: 3,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: trainerTeal
                                                          .withValues(
                                                              alpha: 0.12),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                    child: const Text(
                                                      'OPTION 1 • WHEN AT GYM',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: trainerTeal,
                                                        fontSize: 9.5,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        letterSpacing: 0.8,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                if (isGpsPinned) ...[
                                                  const SizedBox(width: 8),
                                                  const Icon(
                                                    Icons.verified_rounded,
                                                    size: 16,
                                                    color: trainerTeal,
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              'Live Floor GPS',
                                              style: TextStyle(
                                                color: p.textPrimary,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Standing inside your gym? Tap below to capture live phone GPS.',
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            SizedBox(
                                              height: 44,
                                              child: ElevatedButton.icon(
                                                key: const ValueKey(
                                                    'settings_use_gps_btn'),
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: trainerTeal,
                                                  foregroundColor: Colors.white,
                                                  elevation: 0,
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            11),
                                                  ),
                                                ),
                                                onPressed: fetchingGps ||
                                                        resolvingLink
                                                    ? null
                                                    : () async {
                                                        HapticFeedback
                                                            .selectionClick();
                                                        setModalState(() {
                                                          fetchingGps = true;
                                                          gpsError = null;
                                                        });
                                                        final res =
                                                            await GymLocationService
                                                                .captureCurrentCoordinates();
                                                        if (!ctx.mounted) {
                                                          return;
                                                        }
                                                        setModalState(() {
                                                          fetchingGps = false;
                                                          if (res.isSuccess) {
                                                            pinnedLat =
                                                                res.latitude;
                                                            pinnedLng =
                                                                res.longitude;
                                                            pinSource = 'gps';
                                                            editingLocation =
                                                                false;
                                                            clearPin = false;
                                                            requireGps = true;
                                                            mapsLinkCtrl
                                                                .clear();
                                                            linkStatusText =
                                                                null;
                                                            linkStatusIsError =
                                                                false;
                                                            formError = null;
                                                          } else {
                                                            gpsError =
                                                                res.error;
                                                          }
                                                        });
                                                        if (res
                                                            .openLocationSettings) {
                                                          await Geolocator
                                                              .openLocationSettings();
                                                        } else if (res
                                                            .openAppSettings) {
                                                          await Geolocator
                                                              .openAppSettings();
                                                        }
                                                      },
                                                icon: fetchingGps
                                                    ? const SizedBox(
                                                        width: 14,
                                                        height: 14,
                                                        child:
                                                            CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                          color: Colors.white,
                                                        ),
                                                      )
                                                    : const Icon(
                                                        Icons
                                                            .my_location_rounded,
                                                        size: 17,
                                                      ),
                                                label: Text(
                                                  fetchingGps
                                                      ? 'Reading Current GPS...'
                                                      : (isGpsPinned
                                                          ? 'Re-capture Current Location'
                                                          : 'Use Current Location'),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                      // Visual "OR" divider differentiating the two choices
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 10),
                                        child: Row(
                                          children: [
                                            Expanded(
                                                child:
                                                    Divider(color: p.border)),
                                            Container(
                                              margin:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: p.bg,
                                                borderRadius:
                                                    BorderRadius.circular(99),
                                                border:
                                                    Border.all(color: p.border),
                                              ),
                                              child: Text(
                                                'OR',
                                                style: TextStyle(
                                                  color: p.textMuted,
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w900,
                                                  letterSpacing: 1.0,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                                child:
                                                    Divider(color: p.border)),
                                          ],
                                        ),
                                      ),

                                      // OPTION 2: Google Maps Share Link
                                      Container(
                                        padding: const EdgeInsets.all(14),
                                        decoration: BoxDecoration(
                                          color: p.bg,
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: resolvingLink || isMapsPinned
                                                ? p.gold
                                                : (linkStatusIsError
                                                    ? p.danger
                                                        .withValues(alpha: 0.55)
                                                    : p.gold.withValues(
                                                        alpha: 0.35)),
                                            width: isMapsPinned ? 1.5 : 1,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Flexible(
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 7,
                                                      vertical: 3,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: p.gold.withValues(
                                                          alpha: 0.14),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              6),
                                                    ),
                                                    child: Text(
                                                      'OPTION 2 • FROM GOOGLE MAPS',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: p.gold,
                                                        fontSize: 9.5,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        letterSpacing: 0.8,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                InkWell(
                                                  key: const ValueKey(
                                                      'settings_paste_link_btn'),
                                                  onTap: resolvingLink
                                                      ? null
                                                      : pasteMapsLinkFromClipboard,
                                                  borderRadius:
                                                      BorderRadius.circular(7),
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      horizontal: 9,
                                                      vertical: 4,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: p.gold.withValues(
                                                          alpha: 0.16),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              7),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        Icon(
                                                          Icons
                                                              .content_paste_rounded,
                                                          size: 13,
                                                          color: p.gold,
                                                        ),
                                                        const SizedBox(
                                                            width: 4),
                                                        Text(
                                                          'Paste',
                                                          style: TextStyle(
                                                            color: p.gold,
                                                            fontSize: 11,
                                                            fontWeight:
                                                                FontWeight.w900,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              'Paste from Google Maps',
                                              style: TextStyle(
                                                color: p.textPrimary,
                                                fontSize: 14,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'Not at your gym right now? Paste your gym\'s Google Maps share link.',
                                              style: TextStyle(
                                                color: p.textSecondary,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                            const SizedBox(height: 10),
                                            TextField(
                                              key: const ValueKey(
                                                  'settings_maps_link_input'),
                                              controller: mapsLinkCtrl,
                                              onChanged: onMapsLinkChanged,
                                              onSubmitted: resolveMapsLinkInput,
                                              enabled: !resolvingLink,
                                              style: TextStyle(
                                                color: p.textPrimary,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                              decoration: InputDecoration(
                                                hintText:
                                                    'https://maps.app.goo.gl/...',
                                                hintStyle: TextStyle(
                                                  color: p.textMuted,
                                                  fontSize: 12,
                                                ),
                                                isDense: true,
                                                filled: true,
                                                fillColor: p.card,
                                                contentPadding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 12,
                                                  vertical: 11,
                                                ),
                                                suffixIcon: resolvingLink
                                                    ? Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .all(11),
                                                        child: SizedBox(
                                                          width: 16,
                                                          height: 16,
                                                          child:
                                                              CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                            color: p.gold,
                                                          ),
                                                        ),
                                                      )
                                                    : (mapsLinkCtrl
                                                            .text.isNotEmpty
                                                        ? IconButton(
                                                            tooltip:
                                                                'Clear link',
                                                            icon: Icon(
                                                              Icons
                                                                  .close_rounded,
                                                              size: 16,
                                                              color:
                                                                  p.textMuted,
                                                            ),
                                                            onPressed: () {
                                                              mapsLinkCtrl
                                                                  .clear();
                                                              onMapsLinkChanged(
                                                                  '');
                                                            },
                                                          )
                                                        : null),
                                                border: OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  borderSide: BorderSide(
                                                      color: p.border),
                                                ),
                                                enabledBorder:
                                                    OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  borderSide: BorderSide(
                                                      color: p.border),
                                                ),
                                                focusedBorder:
                                                    OutlineInputBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  borderSide:
                                                      BorderSide(color: p.gold),
                                                ),
                                              ),
                                            ),
                                            if (resolvingLink) ...[
                                              const SizedBox(height: 8),
                                              ClipRRect(
                                                borderRadius:
                                                    const BorderRadius.all(
                                                  Radius.circular(99),
                                                ),
                                                child: LinearProgressIndicator(
                                                  minHeight: 3,
                                                  color: p.gold,
                                                  backgroundColor: p.border,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Row(
                                                children: [
                                                  SizedBox(
                                                    width: 12,
                                                    height: 12,
                                                    child:
                                                        CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: p.gold,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      'Reading Google Maps link & fetching gym location...',
                                                      style: TextStyle(
                                                        color: p.gold,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ] else if (linkStatusText !=
                                                null) ...[
                                              const SizedBox(height: 8),
                                              Row(
                                                children: [
                                                  Icon(
                                                    linkStatusIsError
                                                        ? Icons
                                                            .error_outline_rounded
                                                        : Icons
                                                            .check_circle_rounded,
                                                    size: 14,
                                                    color: linkStatusIsError
                                                        ? p.danger
                                                        : p.gold,
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Expanded(
                                                    child: Text(
                                                      linkStatusText!,
                                                      style: TextStyle(
                                                        color: linkStatusIsError
                                                            ? p.danger
                                                            : p.gold,
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                            const SizedBox(height: 10),
                                            InkWell(
                                              key: const ValueKey(
                                                  'settings_toggle_maps_guide'),
                                              onTap: () {
                                                HapticFeedback.selectionClick();
                                                setModalState(() =>
                                                    showMapsGuide =
                                                        !showMapsGuide);
                                              },
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 7,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: p.gold
                                                      .withValues(alpha: 0.08),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  border: Border.all(
                                                    color: p.gold.withValues(
                                                        alpha: 0.25),
                                                  ),
                                                ),
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .help_outline_rounded,
                                                      color: p.gold,
                                                      size: 15,
                                                    ),
                                                    const SizedBox(width: 7),
                                                    Expanded(
                                                      child: Text(
                                                        'How to copy Google Maps link?',
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          color: p.gold,
                                                          fontSize: 11.5,
                                                          fontWeight:
                                                              FontWeight.w800,
                                                        ),
                                                      ),
                                                    ),
                                                    Icon(
                                                      showMapsGuide
                                                          ? Icons
                                                              .keyboard_arrow_up_rounded
                                                          : Icons
                                                              .keyboard_arrow_down_rounded,
                                                      color: p.gold,
                                                      size: 17,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            if (showMapsGuide) ...[
                                              const SizedBox(height: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.all(10),
                                                decoration: BoxDecoration(
                                                  color: p.card,
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  border: Border.all(
                                                      color: p.border),
                                                ),
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  children: [
                                                    Text(
                                                      '1. Tap "Open Google Maps" below & select your gym.\n'
                                                      '2. Tap Share -> Copy link.\n'
                                                      '3. Come back here and tap "Paste" above.',
                                                      style: TextStyle(
                                                        color: p.textSecondary,
                                                        fontSize: 11.5,
                                                        height: 1.45,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 9),
                                                    SizedBox(
                                                      height: 35,
                                                      child:
                                                          OutlinedButton.icon(
                                                        style: OutlinedButton
                                                            .styleFrom(
                                                          foregroundColor:
                                                              p.gold,
                                                          side: BorderSide(
                                                            color: p.gold
                                                                .withValues(
                                                                    alpha:
                                                                        0.45),
                                                          ),
                                                          shape:
                                                              RoundedRectangleBorder(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        9),
                                                          ),
                                                        ),
                                                        onPressed:
                                                            openGoogleMapsForCoords,
                                                        icon: const Icon(
                                                          Icons
                                                              .open_in_new_rounded,
                                                          size: 14,
                                                        ),
                                                        label: const Text(
                                                          'Open Google Maps',
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.w800,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                    if (gpsError != null) ...[
                                      const SizedBox(height: 10),
                                      Text(
                                        gpsError!,
                                        style: TextStyle(
                                          color: p.danger,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 12),
                                    Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: p.bg,
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(color: p.border),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Require GPS Inside Gym',
                                                      style: TextStyle(
                                                        color: p.textPrimary,
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      'Turn off for QR-only / basement gyms',
                                                      style: TextStyle(
                                                        color: p.textMuted,
                                                        fontSize: 11,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Switch.adaptive(
                                                key: const ValueKey(
                                                    'settings_require_gps_switch'),
                                                value: requireGps,
                                                activeThumbColor: trainerTeal,
                                                activeTrackColor: trainerTeal
                                                    .withValues(alpha: 0.35),
                                                onChanged: (v) {
                                                  HapticFeedback
                                                      .selectionClick();
                                                  setModalState(() {
                                                    requireGps = v;
                                                    if (!v) formError = null;
                                                  });
                                                },
                                              ),
                                            ],
                                          ),
                                          if (requireGps) ...[
                                            const SizedBox(height: 10),
                                            Row(
                                              children: [
                                                (80, 'Strict'),
                                                (100, 'Default'),
                                                (150, 'Wide'),
                                              ].map((item) {
                                                final r = item.$1;
                                                final label = item.$2;
                                                final sel = radiusMeters == r;
                                                return Expanded(
                                                  child: Padding(
                                                    padding: EdgeInsets.only(
                                                      right: r == 150 ? 0 : 8,
                                                    ),
                                                    child: InkWell(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              10),
                                                      onTap: () {
                                                        HapticFeedback
                                                            .selectionClick();
                                                        setModalState(() =>
                                                            radiusMeters = r);
                                                      },
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          vertical: 8,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: sel
                                                              ? trainerTeal
                                                                  .withValues(
                                                                      alpha:
                                                                          0.12)
                                                              : p.card,
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(10),
                                                          border: Border.all(
                                                            color: sel
                                                                ? trainerTeal
                                                                : p.border,
                                                          ),
                                                        ),
                                                        child: Column(
                                                          children: [
                                                            Text(
                                                              '${r}m',
                                                              style: TextStyle(
                                                                color: sel
                                                                    ? trainerTeal
                                                                    : p.textPrimary,
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w900,
                                                              ),
                                                            ),
                                                            Text(
                                                              label,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                color: sel
                                                                    ? trainerTeal
                                                                    : p.textMuted,
                                                                fontSize: 10,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                );
                                              }).toList(),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                      decoration: BoxDecoration(
                        color: p.card,
                        border: Border(top: BorderSide(color: p.divider)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (formError != null) ...[
                            Container(
                              key: const ValueKey('settings_form_error'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: p.danger.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: p.danger.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.error_outline_rounded,
                                    color: p.danger,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      formError!,
                                      style: TextStyle(
                                        color: p.danger,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: ElevatedButton(
                              key: isCreatingNewBranch
                                  ? const ValueKey('add_branch_submit_btn')
                                  : null,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: p.goldButton,
                                foregroundColor: p.onAccent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: saving
                                  ? null
                                  : () async {
                                      final gymName = nameCtrl.text.trim();
                                      final gymArea = areaCtrl.text.trim();
                                      final planError =
                                          GymFeePlansEditor.validatePlans(
                                              feePlans);
                                      final cap =
                                          int.tryParse(capCtrl.text.trim());

                                      String? error;
                                      if (gymName.isEmpty ||
                                          gymName.length > 100) {
                                        error =
                                            'Enter a valid Gym Name (1–100 characters).';
                                      } else if (gymArea.isEmpty ||
                                          gymArea.length > 100) {
                                        error = 'Enter your gym Area & City.';
                                      } else if (planError != null) {
                                        error = planError;
                                      } else if (cap == null ||
                                          cap < 1 ||
                                          cap > 10000) {
                                        error =
                                            'Enter a valid Max Floor Capacity (1 – 10,000).';
                                      } else if (!isCreatingNewBranch &&
                                          cap < gym.activeCrowdForDate()) {
                                        error =
                                            'Capacity cannot be less than current floor crowd (${gym.activeCrowdForDate()}).';
                                      } else if (requireGps &&
                                          (pinnedLat == null ||
                                              pinnedLng == null)) {
                                        error =
                                            'Use Current Location or paste a Google Maps link first, or turn OFF "Require GPS Inside Gym".';
                                      }

                                      if (error != null) {
                                        HapticFeedback.heavyImpact();
                                        setModalState(() => formError = error);
                                        return;
                                      }

                                      final mFee = GymFeePlan.resolveMonthlyFee(
                                        feePlans,
                                        fallback: gym.monthlyFee,
                                      );
                                      final pFee = GymFeePlan.resolvePtFee(
                                        feePlans,
                                        fallback: gym.ptFee,
                                      );

                                      HapticFeedback.mediumImpact();
                                      if (isCreatingNewBranch) {
                                        bloc.add(
                                          AddAdditionalGymBranchEvent(
                                            gymName: gymName,
                                            area: gymArea,
                                            gymAudience: gymAudience,
                                            gymTimings: gymTimings,
                                            monthlyFee: mFee,
                                            ptFee: pFee,
                                            maxCapacity: cap!,
                                            feePlans: feePlans,
                                            latitude:
                                                clearPin ? null : pinnedLat,
                                            longitude:
                                                clearPin ? null : pinnedLng,
                                            checkInRadiusMeters: radiusMeters,
                                            requireGpsCheckIn: requireGps,
                                            ptSplitExcludesBaseFee:
                                                ptSplitExcludesBaseFee,
                                            strictTrainerMode:
                                                strictTrainerMode,
                                          ),
                                        );
                                        Navigator.pop(ctx);
                                        messenger.showSnackBar(
                                          SnackBar(
                                            backgroundColor: p.accent,
                                            behavior: SnackBarBehavior.floating,
                                            content: Text(
                                              'Created & switched to $gymName!',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                          ),
                                        );
                                        return;
                                      }

                                      final fs = bloc.firestoreService;
                                      if (fs != null && gym.id.isNotEmpty) {
                                        setModalState(() {
                                          saving = true;
                                          formError = null;
                                        });
                                        try {
                                          await fs
                                              .updateGymSettings(
                                                gymId: gym.id,
                                                name: gymName,
                                                area: gymArea,
                                                gymAudience: gymAudience,
                                                gymTimings: gymTimings,
                                                monthlyFee: mFee,
                                                ptFee: pFee,
                                                maxCapacity: cap!,
                                                feePlans: feePlans,
                                                latitude: pinnedLat,
                                                longitude: pinnedLng,
                                                clearLocation: clearPin,
                                                checkInRadiusMeters:
                                                    radiusMeters,
                                                requireGpsCheckIn: requireGps,
                                                ptSplitExcludesBaseFee:
                                                    ptSplitExcludesBaseFee,
                                                strictTrainerMode:
                                                    strictTrainerMode,
                                              )
                                              .timeout(
                                                const Duration(seconds: 10),
                                              );
                                          bloc.add(
                                            SyncGymTenantEvent(
                                              gym.copyWith(
                                                name: gymName,
                                                area: gymArea,
                                                gymAudience: gymAudience,
                                                gymTimings: gymTimings,
                                                monthlyFee: mFee,
                                                ptFee: pFee,
                                                ptSplitExcludesBaseFee:
                                                    ptSplitExcludesBaseFee,
                                                strictTrainerMode:
                                                    strictTrainerMode,
                                                maxCapacity: cap,
                                                feePlans: feePlans,
                                                latitude: pinnedLat,
                                                longitude: pinnedLng,
                                                clearLocation: clearPin,
                                                checkInRadiusMeters:
                                                    radiusMeters,
                                                requireGpsCheckIn: requireGps,
                                              ),
                                            ),
                                          );
                                        } on TimeoutException {
                                          if (!ctx.mounted) return;
                                          setModalState(() {
                                            saving = false;
                                            formError =
                                                'Could not reach database — turn on internet / Wi-Fi and try Save again.';
                                          });
                                          return;
                                        } catch (e) {
                                          final diag = await fs
                                              .diagnoseGymWriteAccess(gym.id);
                                          if (!ctx.mounted) return;
                                          setModalState(() {
                                            saving = false;
                                            formError =
                                                'Failed to save in DB: $e ($diag)';
                                          });
                                          return;
                                        }
                                      } else {
                                        bloc.add(
                                          UpdateGymSettingsEvent(
                                            name: gymName,
                                            area: gymArea,
                                            gymAudience: gymAudience,
                                            gymTimings: gymTimings,
                                            monthlyFee: mFee,
                                            ptFee: pFee,
                                            ptSplitExcludesBaseFee:
                                                ptSplitExcludesBaseFee,
                                            strictTrainerMode:
                                                strictTrainerMode,
                                            maxCapacity: cap!,
                                            feePlans: feePlans,
                                            latitude: pinnedLat,
                                            longitude: pinnedLng,
                                            clearLocation: clearPin,
                                            checkInRadiusMeters: radiusMeters,
                                            requireGpsCheckIn: requireGps,
                                          ),
                                        );
                                      }

                                      if (!ctx.mounted) return;
                                      Navigator.pop(ctx);
                                      messenger.showSnackBar(
                                        SnackBar(
                                          backgroundColor: p.goldButton,
                                          content: Text(
                                            'Gym settings & location saved!',
                                            style: TextStyle(
                                              color: p.onAccent,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                              child: saving
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: p.onAccent,
                                      ),
                                    )
                                  : Text(
                                      isCreatingNewBranch
                                          ? 'CREATE & SWITCH TO BRANCH'
                                          : 'SAVE SETTINGS',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1.0,
                                      ),
                                    ),
                            ),
                          ),
                          if (!isCreatingNewBranch &&
                              bloc.state.gyms.length > 1) ...[
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              height: 42,
                              child: OutlinedButton.icon(
                                key: const ValueKey(
                                  'settings_delete_branch_btn',
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: p.danger,
                                  side: BorderSide(
                                    color: p.danger.withValues(alpha: 0.35),
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: saving
                                    ? null
                                    : () async {
                                        final deleted =
                                            await showOwnerDeleteBranchDialog(
                                          ctx,
                                          targetGym: gym,
                                          blocOverride: bloc,
                                        );
                                        if (deleted && ctx.mounted) {
                                          Navigator.pop(ctx);
                                        }
                                      },
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 17,
                                ),
                                label: Text(
                                  'Delete ${gym.name} Branch',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
