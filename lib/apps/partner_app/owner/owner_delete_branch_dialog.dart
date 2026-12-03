import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/services/owner_report_export_service.dart';
import '../../../domain/models/gym_tenant.dart';
import '../../../shared_bloc/smart_gym_bloc.dart';
import '../../../shared_bloc/smart_gym_event.dart';

/// Enforces the 4-rule Safe Branch Deletion policy:
/// 1. Single remaining branch (`gyms.length <= 1`) -> never deletable.
/// 2. Active Paid Subscription (`!isTrial && daysLeft >= 0`) -> blocked with
///    a clear protection message showing the active expiry date.
/// 3. Unpaid Trial / Expired with `0` members & `0` trainers -> fast 1-tap
///    confirmation dialog (ideal for test/mistake branches).
/// 4. Unpaid Trial / Expired WITH members or trainers -> warning dialog with
///    1-tap CSV Backup shortcut + requires typing `DELETE` to confirm.
Future<bool> showOwnerDeleteBranchDialog(
  BuildContext context, {
  required GymTenant targetGym,
  SmartGymBloc? blocOverride,
  int? overrideMemberCountForTesting,
  int? overrideTrainerCountForTesting,
}) async {
  final bloc = blocOverride ?? context.read<SmartGymBloc>();
  final state = bloc.state;

  // Rule 1: Cannot delete the last remaining branch
  if (state.gyms.length <= 1) return false;

  HapticFeedback.mediumImpact();
  const p = AppPalette.light;
  final messenger = ScaffoldMessenger.of(context);
  final sub = targetGym.subscription;
  final daysLeft = sub.daysRemaining();
  final isActivePaid = !sub.isTrial && daysLeft >= 0;

  // Rule 4: Active Paid Subscription is protected from deletion
  if (isActivePaid) {
    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => Theme(
        data: AppTheme.lightTheme,
        child: AlertDialog(
          backgroundColor: p.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: p.accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.verified_user_rounded,
                  color: p.accent,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Active Paid Plan Protected',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            '${targetGym.name} has an active ${sub.planBadgeLabel} plan valid till ${sub.formattedExpiryLabel()} (${daysLeft}d remaining).\n\nPaid branches cannot be deleted while their subscription is active.',
            style: TextStyle(
              color: p.textSecondary,
              fontSize: 13,
              height: 1.4,
              fontWeight: FontWeight.w600,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dlgCtx).pop(),
              child: Text(
                'GOT IT',
                style: TextStyle(
                  color: p.gold,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return false;
  }

  // Resolve exact member & trainer counts for targetGym
  int memberCount;
  int trainerCount;
  if (overrideMemberCountForTesting != null ||
      overrideTrainerCountForTesting != null) {
    memberCount = overrideMemberCountForTesting ?? 0;
    trainerCount = overrideTrainerCountForTesting ?? 0;
  } else if (bloc.firestoreService != null) {
    try {
      final counts =
          await bloc.firestoreService!.fetchBranchRecordCounts(targetGym.id);
      memberCount = counts.memberCount;
      trainerCount = counts.trainerCount;
    } catch (_) {
      final isCurrent = targetGym.id == state.currentGym.id;
      memberCount = isCurrent ? state.members.length : 0;
      trainerCount = isCurrent ? state.trainers.length : 0;
    }
  } else {
    final isCurrent = targetGym.id == state.currentGym.id;
    memberCount = isCurrent ? state.members.length : 0;
    trainerCount = isCurrent ? state.trainers.length : 0;
  }

  if (!context.mounted) return false;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => _DeleteBranchConfirmDialog(
      targetGym: targetGym,
      bloc: bloc,
      memberCount: memberCount,
      trainerCount: trainerCount,
    ),
  );

  if (confirmed != true) return false;

  bloc.add(DeleteGymBranchEvent(gymId: targetGym.id));
  messenger.showSnackBar(
    SnackBar(
      backgroundColor: p.textPrimary,
      behavior: SnackBarBehavior.floating,
      content: Text(
        '${targetGym.name} removed.',
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
  return true;
}

class _DeleteBranchConfirmDialog extends StatefulWidget {
  final GymTenant targetGym;
  final SmartGymBloc bloc;
  final int memberCount;
  final int trainerCount;

  const _DeleteBranchConfirmDialog({
    required this.targetGym,
    required this.bloc,
    required this.memberCount,
    required this.trainerCount,
  });

  @override
  State<_DeleteBranchConfirmDialog> createState() =>
      _DeleteBranchConfirmDialogState();
}

class _DeleteBranchConfirmDialogState
    extends State<_DeleteBranchConfirmDialog> {
  final TextEditingController _confirmCtrl = TextEditingController();
  bool _exportingCsv = false;

  @override
  void dispose() {
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const p = AppPalette.light;
    final hasRecords = widget.memberCount > 0 || widget.trainerCount > 0;
    final canConfirm =
        !hasRecords || _confirmCtrl.text.trim().toUpperCase() == 'DELETE';

    return Theme(
      data: AppTheme.lightTheme,
      child: AlertDialog(
        backgroundColor: p.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
        ),
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: p.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.delete_forever_rounded,
                color: p.danger,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Delete ${widget.targetGym.name}?',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!hasRecords)
                Text(
                  'This branch has 0 members and no active paid plan. It will be removed from your account immediately.',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: p.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: p.danger.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    'Warning: ${widget.targetGym.name} has ${widget.memberCount} member(s) and ${widget.trainerCount} trainer(s). Deleting permanently erases its records and unlinks staff/member logins.',
                    style: TextStyle(
                      color: p.danger,
                      fontSize: 12,
                      height: 1.38,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (widget.memberCount > 0 &&
                    widget.targetGym.id == widget.bloc.state.currentGym.id &&
                    widget.bloc.state.members.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.textPrimary,
                      side: BorderSide(color: p.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                    ),
                    onPressed: _exportingCsv
                        ? null
                        : () async {
                            setState(() => _exportingCsv = true);
                            try {
                              await OwnerReportExportService.exportCsv(
                                gym: widget.targetGym,
                                members: widget.bloc.state.members,
                              );
                            } catch (_) {}
                            if (mounted) {
                              setState(() => _exportingCsv = false);
                            }
                          },
                    icon: Icon(
                      Icons.download_rounded,
                      size: 16,
                      color: p.gold,
                    ),
                    label: Text(
                      _exportingCsv
                          ? 'Exporting Backup...'
                          : 'Export Backup CSV First',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  'Type DELETE below to confirm permanent removal:',
                  style: TextStyle(
                    color: p.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('delete_branch_confirm_input'),
                  controller: _confirmCtrl,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(
                    color: p.textPrimary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                  decoration: InputDecoration(
                    hintText: 'DELETE',
                    isDense: true,
                    filled: true,
                    fillColor: p.bg,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: BorderSide(color: p.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: BorderSide(color: p.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: BorderSide(color: p.danger, width: 1.5),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Cancel',
              style: TextStyle(
                color: p.textSecondary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          ElevatedButton(
            key: const ValueKey('confirm_delete_branch_btn'),
            style: ElevatedButton.styleFrom(
              backgroundColor: p.danger,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
            onPressed: canConfirm
                ? () {
                    HapticFeedback.heavyImpact();
                    Navigator.of(context).pop(true);
                  }
                : null,
            child: Text(
              hasRecords ? 'Permanently Delete' : 'Delete Branch',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
