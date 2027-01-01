import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/cred_neopop_widgets.dart';
import '../../../../data/services/member_whatsapp_service.dart';
import '../../../../data/services/owner_report_export_service.dart';
import '../../../../data/services/upi_proof_ocr_service.dart';
import '../../../../domain/models/gym_fee_plan.dart';
import '../../../../domain/models/gym_member.dart';
import '../../../../shared_bloc/smart_gym_bloc.dart';
import '../../../../shared_bloc/smart_gym_event.dart';
import '../../../../shared_bloc/smart_gym_state.dart';
import '../../shared/upi_payment_proof_section.dart';
import 'owner_subscription_screen.dart';

/// Formats integer rupee values using Indian comma grouping (e.g. `₹1,50,000`).
String formatInr(int amount) {
  final s = amount.toString();
  if (s.length <= 3) return '₹$s';
  final last3 = s.substring(s.length - 3);
  final rest = s.substring(0, s.length - 3);
  final reg = RegExp(r'(\d+?)(?=(\d\d)+$)');
  return '₹${rest.replaceAllMapped(reg, (m) => '${m[1]},')},$last3';
}

/// Separate screen housing the full member directory, search, filters,
/// payment proofs, pending dues collection, and removal actions.
class OwnerAuditLogScreen extends StatefulWidget {
  final String initialFilter;
  final bool embedded;
  final String? activeFilter;
  final ValueChanged<String>? onFilterChanged;
  final ValueChanged<double>? onHeaderCollapseChanged;

  const OwnerAuditLogScreen({
    super.key,
    this.initialFilter = 'All',
    this.embedded = false,
    this.activeFilter,
    this.onFilterChanged,
    this.onHeaderCollapseChanged,
  });

  /// Pushes [OwnerAuditLogScreen] wired with the active [SmartGymBloc].
  static Future<void> open(
    BuildContext context, {
    String initialFilter = 'All',
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: context.read<SmartGymBloc>(),
          child: OwnerAuditLogScreen(initialFilter: initialFilter),
        ),
      ),
    );
  }

  @override
  State<OwnerAuditLogScreen> createState() => _OwnerAuditLogScreenState();
}

enum _MemberSort {
  recent('Recent Joined'),
  expiringFirst('Expiring First'),
  highestDue('Highest Due'),
  highestFee('Highest Fee'),
  nameAz('Name A–Z');

  final String label;
  const _MemberSort(this.label);
}

class _OwnerAuditLogScreenState extends State<OwnerAuditLogScreen>
    with SingleTickerProviderStateMixin {
  final TextEditingController _searchCtrl = TextEditingController();
  late final AnimationController _headerCollapseCtrl;
  String _searchQuery = '';
  late String _selectedFilter;
  _MemberSort _sortBy = _MemberSort.recent;

  static const _allSupportedFilters = [
    'All',
    'Active',
    'In Floor',
    'Expiring Soon',
    'Expired',
    'Expiring', // legacy alias mapped dynamically
    'Dues',
    'PT VIP',
    'Regular',
    'Online',
    'Cash',
  ];

  int _countForFilter(String filter, List<GymMember> all) {
    return switch (filter) {
      'All' => all.length,
      'Active' => all.where((m) => !m.isExpired).length,
      'In Floor' => all.where((m) => m.isInFloorToday()).length,
      'Expiring Soon' => all.where((m) => m.isExpiringSoon).length,
      'Expired' => all.where((m) => m.isExpired).length,
      'Dues' => all.where((m) => m.hasDue).length,
      'PT VIP' => all.where((m) => m.isPtClient).length,
      'Regular' => all.where((m) => !m.isPtClient).length,
      'Online' => all.where((m) => m.paymentMode == 'Online').length,
      'Cash' => all.where((m) => m.paymentMode != 'Online').length,
      _ => all.length,
    };
  }

  List<String> _availableFilters(List<GymMember> all) {
    if (all.isEmpty) return const ['All'];
    final hasPt = all.any((m) => m.isPtClient);
    final hasRegular = all.any((m) => !m.isPtClient);
    return [
      'All',
      if (all.any((m) => !m.isExpired)) 'Active',
      if (all.any((m) => m.hasDue)) 'Dues',
      if (all.any((m) => m.isExpired)) 'Expired',
      if (all.any((m) => m.isExpiringSoon)) 'Expiring Soon',
      if (all.any((m) => m.isInFloorToday())) 'In Floor',
      if (hasPt) 'PT VIP',
      if (hasPt && hasRegular) 'Regular',
      if (all.any((m) => m.paymentMode == 'Online')) 'Online',
      if (all.any((m) => m.paymentMode != 'Online')) 'Cash',
    ];
  }

  String _effectiveFilterFor(List<GymMember> all) {
    var candidate =
        widget.onFilterChanged != null ? widget.activeFilter : _selectedFilter;
    if (candidate == 'Expiring') {
      if (all.any((m) => m.isExpiringSoon)) {
        candidate = 'Expiring Soon';
      } else if (all.any((m) => m.isExpired)) {
        candidate = 'Expired';
      }
    }
    final available = _availableFilters(all);
    if (candidate != null && available.contains(candidate)) return candidate;
    return 'All';
  }

  void _selectFilter(String f) {
    if (widget.onFilterChanged != null) {
      widget.onFilterChanged!(f);
    } else {
      setState(() => _selectedFilter = f);
    }
  }

  @override
  void initState() {
    super.initState();
    _headerCollapseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(() {
        widget.onHeaderCollapseChanged?.call(_headerCollapseCtrl.value);
      });
    final initial = widget.activeFilter ?? widget.initialFilter;
    _selectedFilter =
        _allSupportedFilters.contains(initial) ? initial : 'All';
  }

  @override
  void dispose() {
    _headerCollapseCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _handleVerticalScroll(
    ScrollNotification notification,
    int visibleCount,
  ) {
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;

    // Only animate/collapse when more than 2 member cards are shown
    if (visibleCount <= 2) {
      if (_headerCollapseCtrl.value > 0.0 && !_headerCollapseCtrl.isAnimating) {
        _headerCollapseCtrl.animateTo(0.0, curve: Curves.easeOutCubic);
      }
      return false;
    }

    if (metrics.pixels <= 4) {
      if (_headerCollapseCtrl.value > 0.0 && !_headerCollapseCtrl.isAnimating) {
        _headerCollapseCtrl.animateTo(0.0, curve: Curves.easeOutCubic);
      }
      return false;
    }

    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta;
      if (delta != null &&
          metrics.pixels > 0 &&
          metrics.pixels < metrics.maxScrollExtent) {
        final next = (_headerCollapseCtrl.value + (delta / 56.0)).clamp(
          0.0,
          1.0,
        );
        if (next != _headerCollapseCtrl.value) {
          _headerCollapseCtrl.value = next;
        }
      }
    } else if (notification is ScrollEndNotification) {
      final target =
          (metrics.pixels <= 16 || _headerCollapseCtrl.value < 0.45)
              ? 0.0
              : 1.0;
      if (_headerCollapseCtrl.value != target) {
        _headerCollapseCtrl.animateTo(target, curve: Curves.easeOutCubic);
      }
    }
    return false;
  }

  void _collectMemberDue(BuildContext context, GymMember m) {
    final p = AppPalette.of(context);
    HapticFeedback.mediumImpact();
    final collected = m.dueAmount;
    context.read<SmartGymBloc>().add(
          CollectMemberDueEvent(
            memberId: m.id,
            duePaid: collected,
          ),
        );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: p.snackBg,
        content: Text(
          '✅ Collected ₹$collected balance from ${m.respectfulName}',
          style: TextStyle(
            color: p.isDark ? AppTheme.accent : Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  List<GymMember> _applyFilter(List<GymMember> all) {
    final effective = _effectiveFilterFor(all);
    final matched = all.where((m) {
      final matchesFilter = switch (effective) {
        'Active' => !m.isExpired,
        'In Floor' => m.isInFloorToday(),
        'Expiring Soon' => m.isExpiringSoon,
        'Expired' => m.isExpired,
        'Dues' => m.hasDue,
        'PT VIP' => m.isPtClient,
        'Regular' => !m.isPtClient,
        'Online' => m.paymentMode == 'Online',
        'Cash' => m.paymentMode != 'Online',
        _ => true,
      };
      if (!matchesFilter) return false;
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return m.name.toLowerCase().contains(q) ||
          m.respectfulName.toLowerCase().contains(q) ||
          m.genderLabel.toLowerCase().contains(q) ||
          m.phone.toLowerCase().contains(q) ||
          m.planTitle.toLowerCase().contains(q) ||
          (m.assignedTrainer?.toLowerCase().contains(q) ?? false) ||
          m.paymentReference.toLowerCase().contains(q);
    }).toList();

    switch (_sortBy) {
      case _MemberSort.recent:
        return GymMember.sortNewestJoinedFirst(matched);
      case _MemberSort.expiringFirst:
        matched.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
      case _MemberSort.highestDue:
        matched.sort((a, b) => b.dueAmount.compareTo(a.dueAmount));
      case _MemberSort.highestFee:
        matched.sort((a, b) => b.feePaid.compareTo(a.feePaid));
      case _MemberSort.nameAz:
        matched.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    }
    return matched;
  }

  Future<void> _confirmRemoveMember(BuildContext context, GymMember m) async {
    final p = AppPalette.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.card,
        title: Text(
          'Remove ${m.respectfulName}?',
          style: TextStyle(
            color: p.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        content: Text(
          'This will remove this member from your gym directory and database.',
          style: TextStyle(color: p.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: p.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm == true && context.mounted) {
      context.read<SmartGymBloc>().add(
            RemoveMemberFromGymEvent(
              memberId: m.id,
              phone: m.phone,
              memberName: m.respectfulName,
              details: '${m.planTitle} • ₹${m.feePaid}',
            ),
          );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: p.snackBg,
          content: Text(
            '${m.respectfulName} removed from gym.',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    }
  }

  void _showEditMemberSheet(
    BuildContext context,
    GymMember m,
    SmartGymState state,
  ) {
    if (!OwnerSubscriptionScreen.guardWriteAccess(
      context,
      state,
      actionLabel: 'edit member details',
    )) {
      return;
    }
    final p = AppPalette.of(context);
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(minWidth: double.infinity),
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => BlocProvider.value(
        value: context.read<SmartGymBloc>(),
        child: _EditMemberSheet(member: m, state: state),
      ),
    );
  }

  Future<void> _exportMembersReport(
    BuildContext context, {
    required SmartGymState state,
    required List<GymMember> members,
    required bool asPdf,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final p = AppPalette.of(context);
    final label = _effectiveFilterFor(state.members);
    HapticFeedback.mediumImpact();
    try {
      if (asPdf) {
        await OwnerReportExportService.exportPdf(
          gym: state.currentGym,
          members: members,
          filterLabel: label,
        );
      } else {
        await OwnerReportExportService.exportCsv(
          gym: state.currentGym,
          members: members,
          filterLabel: label,
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: p.danger,
          content: Text(
            'Could not export report: $e',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    }
  }

  void _showRenewMemberSheet(
    BuildContext context,
    GymMember m,
    SmartGymState state,
  ) {
    if (!OwnerSubscriptionScreen.guardWriteAccess(
      context,
      state,
      actionLabel: 'renew memberships',
    )) {
      return;
    }
    showPartnerRenewMemberSheet(context, member: m, state: state);
  }

  void _showPaymentProofDialog(BuildContext context, GymMember m) {
    final p = AppPalette.of(context);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: p.card,
        title: Text(
          '${m.respectfulName} • Payment Proof',
          style: TextStyle(
            color: p.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w900,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m.paymentReference.isNotEmpty)
              Text(
                'UTR / Ref: ${m.paymentReference}',
                style: TextStyle(
                  color: p.gold,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            if (m.paymentProofBase64.isNotEmpty) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  base64Decode(m.paymentProofBase64),
                  fit: BoxFit.contain,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (context) {
          final p = AppPalette.of(context);
          return BlocBuilder<SmartGymBloc, SmartGymState>(
            builder: (context, state) {
              final gym = state.currentGym;
              final filteredMembers = _applyFilter(state.members);

              final collapsibleTitleHeader = widget.embedded
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              'WHO JOINED & AUDIT LOG',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.5,
                                color: p.textMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${filteredMembers.length} of ${state.members.length} shown',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: p.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          if (Navigator.of(context).canPop()) ...[
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              onPressed: () => Navigator.of(context).maybePop(),
                              icon: Icon(
                                Icons.arrow_back_rounded,
                                color: p.textPrimary,
                                size: 21,
                              ),
                            ),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Who Joined & Audit Log',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w900,
                                    color: p.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${gym.name} • ${filteredMembers.length} of ${state.members.length} shown',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );

              if (filteredMembers.length <= 2 &&
                  _headerCollapseCtrl.value > 0.0 &&
                  !_headerCollapseCtrl.isAnimating) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _headerCollapseCtrl.value > 0.0) {
                    _headerCollapseCtrl.animateTo(
                      0.0,
                      curve: Curves.easeOutCubic,
                    );
                  }
                });
              }

              final content = NotificationListener<ScrollNotification>(
                onNotification: (n) =>
                    _handleVerticalScroll(n, filteredMembers.length),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnimatedBuilder(
                      animation: _headerCollapseCtrl,
                      builder: (context, pinnedControls) {
                        final t = Curves.easeOutCubic.transform(
                          _headerCollapseCtrl.value,
                        );
                        return Container(
                          color: p.bg,
                          padding: EdgeInsets.fromLTRB(
                            16,
                            10 - (4 * t),
                            16,
                            10,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ClipRect(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  heightFactor: (1.0 - t).clamp(0.0, 1.0),
                                  child: Opacity(
                                    opacity:
                                        (1.0 - (t * 1.25)).clamp(0.0, 1.0),
                                    child: collapsibleTitleHeader,
                                  ),
                                ),
                              ),
                              pinnedControls!,
                            ],
                          ),
                        );
                      },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const ValueKey('audit_log_search_input'),
                              controller: _searchCtrl,
                              onChanged: (v) =>
                                  setState(() => _searchQuery = v.trim()),
                              style: TextStyle(
                                color: p.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                              decoration: InputDecoration(
                                hintText:
                                    'Search name, phone, plan, or coach...',
                                hintStyle: TextStyle(
                                  color: p.textMuted,
                                  fontSize: 13,
                                ),
                                prefixIcon: Icon(
                                  Icons.search_rounded,
                                  color: p.gold,
                                  size: 20,
                                ),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? IconButton(
                                        icon: Icon(
                                          Icons.close_rounded,
                                          color: p.textSecondary,
                                          size: 18,
                                        ),
                                        onPressed: () {
                                          _searchCtrl.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                      )
                                    : null,
                                filled: true,
                                fillColor: p.card,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: p.border),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: p.border),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  borderSide: BorderSide(color: p.gold),
                                ),
                              ),
                            ),
                          ),
                          if (state.members.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            PopupMenuButton<String>(
                              key: const ValueKey('audit_log_export_btn'),
                              tooltip: 'Export CSV or PDF Report',
                              color: p.card,
                              onSelected: (mode) => _exportMembersReport(
                                context,
                                state: state,
                                members: filteredMembers,
                                asPdf: mode == 'pdf',
                              ),
                              itemBuilder: (_) => [
                                PopupMenuItem<String>(
                                  value: 'csv',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.table_chart_rounded,
                                        size: 18,
                                        color: p.accent,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Export CSV (Excel)',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                PopupMenuItem<String>(
                                  value: 'pdf',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.picture_as_pdf_rounded,
                                        size: 18,
                                        color: p.gold,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Export PDF Report',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              child: Container(
                                height: 46,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: p.card,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: p.border),
                                ),
                                child: Icon(
                                  Icons.ios_share_rounded,
                                  size: 18,
                                  color: p.gold,
                                ),
                              ),
                            ),
                          ],
                          if (state.members.length > 1) ...[
                            const SizedBox(width: 8),
                            PopupMenuButton<_MemberSort>(
                              key: const ValueKey('audit_log_sort_btn'),
                              tooltip: 'Sort Members',
                              color: p.card,
                              onSelected: (s) {
                                HapticFeedback.selectionClick();
                                setState(() => _sortBy = s);
                              },
                              itemBuilder: (_) => _MemberSort.values.map((s) {
                                final active = _sortBy == s;
                                return PopupMenuItem<_MemberSort>(
                                  value: s,
                                  child: Row(
                                    children: [
                                      Icon(
                                        active
                                            ? Icons.radio_button_checked_rounded
                                            : Icons.radio_button_off_rounded,
                                        size: 17,
                                        color: active ? p.gold : p.textMuted,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        s.label,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: active
                                              ? FontWeight.w800
                                              : FontWeight.w600,
                                          color: active
                                              ? p.gold
                                              : p.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                              child: Container(
                                height: 46,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: _sortBy == _MemberSort.recent
                                      ? p.card
                                      : p.cardSubtle,
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(
                                    color: _sortBy == _MemberSort.recent
                                        ? p.border
                                        : p.gold.withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.swap_vert_rounded,
                                      size: 19,
                                      color: p.gold,
                                    ),
                                    if (_sortBy != _MemberSort.recent) ...[
                                      const SizedBox(width: 4),
                                      Text(
                                        _sortBy.label,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: p.gold,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (state.members.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Builder(
                          builder: (context) {
                            final availableFilters =
                                _availableFilters(state.members);
                            final effective =
                                _effectiveFilterFor(state.members);

                            return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              child: Row(
                                children: availableFilters.map((f) {
                                  final sel = effective == f;
                                  final count =
                                      _countForFilter(f, state.members);
                                  final isAlertChip =
                                      f == 'Expired' || f == 'Dues';
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: ChoiceChip(
                                      showCheckmark: false,
                                      visualDensity: VisualDensity.compact,
                                      materialTapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      label: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            f,
                                            style: TextStyle(
                                              color: sel
                                                  ? p.onAccent
                                                  : (isAlertChip
                                                      ? p.danger
                                                      : p.textSecondary),
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          const SizedBox(width: 5),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 5.5,
                                              vertical: 1,
                                            ),
                                            decoration: BoxDecoration(
                                              color: sel
                                                  ? p.onAccent.withValues(
                                                      alpha: 0.22,
                                                    )
                                                  : (isAlertChip
                                                      ? p.danger.withValues(
                                                          alpha: 0.10,
                                                        )
                                                      : p.bg),
                                              borderRadius:
                                                  BorderRadius.circular(99),
                                            ),
                                            child: Text(
                                              '$count',
                                              style: TextStyle(
                                                color: sel
                                                    ? p.onAccent
                                                    : (isAlertChip
                                                        ? p.danger
                                                        : p.textMuted),
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      selected: sel,
                                      selectedColor: isAlertChip
                                          ? p.danger
                                          : p.goldButton,
                                      backgroundColor: p.card,
                                      side: BorderSide(
                                        color: sel
                                            ? (isAlertChip
                                                ? p.danger
                                                : p.goldButton)
                                            : (isAlertChip
                                                ? p.danger.withValues(
                                                    alpha: 0.30,
                                                  )
                                                : p.border),
                                      ),
                                      onSelected: (_) {
                                        HapticFeedback.selectionClick();
                                        _selectFilter(f);
                                      },
                                    ),
                                  );
                                }).toList(),
                              ),
                            );
                          },
                        ),
                      ],
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      color: p.gold,
                      backgroundColor: p.card,
                      onRefresh: () async {
                        context
                            .read<SmartGymBloc>()
                            .add(const RefreshGymDataEvent());
                        await Future<void>.delayed(
                          const Duration(milliseconds: 450),
                        );
                      },
                      child: ListView(
                        cacheExtent: 600,
                        physics: const AlwaysScrollableScrollPhysics(
                          parent: ClampingScrollPhysics(),
                        ),
                        padding: EdgeInsets.fromLTRB(
                          16,
                          2,
                          16,
                          widget.embedded ? 104 : 36,
                        ),
                        children: [
                          if (state.members.isEmpty)
                            const CredEmptyState(
                              icon: Icons.people_outline_rounded,
                              label: 'No members enrolled yet.',
                              padding: EdgeInsets.symmetric(vertical: 28),
                            )
                          else if (filteredMembers.isEmpty)
                            const CredEmptyState(
                              icon: Icons.search_off_rounded,
                              label: 'No matching members.',
                              padding: EdgeInsets.symmetric(vertical: 28),
                            ),
                      ...List.generate(filteredMembers.length, (i) {
                        final GymMember m = filteredMembers[i];
                        final statusColor = m.isExpired
                            ? p.danger
                            : (m.isExpiringSoon ? p.amber : p.accent);
                        final statusText = m.isExpired
                            ? 'Expired'
                            : '${m.daysLeft}d left';
                        final hasAssignedTrainer = m.isPtClient &&
                            (m.assignedTrainer?.trim().isNotEmpty ?? false);
                        final hasAddedBy =
                            m.addedByTrainer.trim().isNotEmpty;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: CredMetalCard(
                            glowColor: m.isPtClient
                                ? p.gold
                                : (p.isDark ? p.accent : p.textMuted),
                            padding: const EdgeInsets.all(14),
                            borderRadius: 20,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Header: Member Name, Gender, Phone + Status Pill + 3-Dot Menu
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                m.respectfulName,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 16,
                                                  letterSpacing: -0.2,
                                                  color: p.textPrimary,
                                                ),
                                              ),
                                              if (m.genderLabel.isNotEmpty)
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 6.5,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: p.cardSubtle,
                                                    borderRadius:
                                                        BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    m.genderLabel,
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: p.textSecondary,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          if (m.phone.trim().isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              m.phone.trim(),
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: p.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 4.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: statusColor.withValues(
                                          alpha: 0.11,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        statusText,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: statusColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    PopupMenuButton<String>(
                                      color: p.card,
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          left: 4,
                                          top: 2,
                                          bottom: 4,
                                        ),
                                        child: Icon(
                                          Icons.more_vert_rounded,
                                          color: p.textMuted,
                                          size: 20,
                                        ),
                                      ),
                                      onSelected: (val) async {
                                        if (val == 'edit') {
                                          _showEditMemberSheet(
                                            context,
                                            m,
                                            state,
                                          );
                                          return;
                                        }
                                        if (val == 'renew') {
                                          _showRenewMemberSheet(
                                            context,
                                            m,
                                            state,
                                          );
                                          return;
                                        }
                                        if (val == 'welcome') {
                                          HapticFeedback.selectionClick();
                                          await MemberWhatsAppService
                                              .sendWelcomePass(
                                            context: context,
                                            gymName: gym.name,
                                            member: m,
                                          );
                                          return;
                                        }
                                        if (val == 'remind_due') {
                                          HapticFeedback.selectionClick();
                                          await MemberWhatsAppService
                                              .sendDueReminder(
                                            context: context,
                                            gymName: gym.name,
                                            member: m,
                                          );
                                          return;
                                        }
                                        if (val == 'mark_paid') {
                                          _collectMemberDue(context, m);
                                          return;
                                        }
                                        if (val == 'remove') {
                                          await _confirmRemoveMember(
                                            context,
                                            m,
                                          );
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        PopupMenuItem<String>(
                                          value: 'edit',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.edit_note_rounded,
                                                color: p.textPrimary,
                                                size: 19,
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  'Edit Details',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.textPrimary,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem<String>(
                                          value: 'renew',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.autorenew_rounded,
                                                color: p.gold,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  'Renew Plan',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.gold,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem<String>(
                                          value: 'welcome',
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.chat_rounded,
                                                color: MemberWhatsAppService
                                                    .whatsappGreen,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  'Send Welcome Pass',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.textPrimary,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (m.hasDue) ...[
                                          PopupMenuItem<String>(
                                            value: 'remind_due',
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons
                                                      .notifications_active_rounded,
                                                  color: p.amber,
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    'WhatsApp Due Reminder',
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: p.amber,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem<String>(
                                            value: 'mark_paid',
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons.check_circle_rounded,
                                                  color: p.accent,
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 8),
                                                Flexible(
                                                  child: Text(
                                                    'Mark ₹${m.dueAmount} Due Paid',
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: p.accent,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                        PopupMenuItem<String>(
                                          value: 'remove',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.person_remove_rounded,
                                                color: p.danger,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  'Remove Member',
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: p.danger,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),

                                const SizedBox(height: 10),

                                // Category-wise Column Stack (One-by-one rows — zero hidden content)
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 10.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.bg,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: p.border),
                                  ),
                                  child: Column(
                                    children: [
                                      // 1. Plan
                                      _MemberDetailRow(
                                        label: 'Plan',
                                        p: p,
                                        valueWidget: Wrap(
                                          spacing: 6,
                                          runSpacing: 4,
                                          alignment: WrapAlignment.end,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              m.planTitle,
                                              textAlign: TextAlign.right,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w800,
                                                color: m.isPtClient
                                                    ? p.gold
                                                    : p.textPrimary,
                                              ),
                                            ),
                                            if (m.isPtClient &&
                                                !m.planTitle
                                                    .toLowerCase()
                                                    .contains('pt'))
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 1.5,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: p.cardSubtle,
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  'PT',
                                                  style: TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w900,
                                                    color: p.gold,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),

                                      // 2. PT Trainer (only when PT is enabled & trainer assigned)
                                      if (hasAssignedTrainer) ...[
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 5,
                                          ),
                                          child: Divider(
                                            height: 1,
                                            color: p.divider,
                                          ),
                                        ),
                                        _MemberDetailRow(
                                          label: 'PT Trainer',
                                          p: p,
                                          valueWidget: Text(
                                            m.assignedTrainer!.trim(),
                                            textAlign: TextAlign.right,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w800,
                                              color: p.gold,
                                            ),
                                          ),
                                        ),
                                      ],

                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 5,
                                        ),
                                        child: Divider(
                                          height: 1,
                                          color: p.divider,
                                        ),
                                      ),

                                      // 3. Fee Paid + Optional Gym/PT Breakdown + Payment Mode + Proof
                                      _MemberDetailRow(
                                        label: 'Fee Paid',
                                        p: p,
                                        valueWidget: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              alignment: WrapAlignment.end,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Text(
                                                  formatInr(m.feePaid),
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w900,
                                                    color: p.textPrimary,
                                                  ),
                                                ),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 6.5,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: (m.paymentMode ==
                                                                'Online'
                                                            ? p.gold
                                                            : p.accent)
                                                        .withValues(
                                                          alpha: 0.12,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                      6,
                                                    ),
                                                  ),
                                                  child: Text(
                                                    m.paymentMode.toUpperCase(),
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: m.paymentMode ==
                                                              'Online'
                                                          ? p.gold
                                                          : p.accent,
                                                    ),
                                                  ),
                                                ),
                                                if (m.paymentMode == 'Online' &&
                                                    (m.paymentProofBase64
                                                            .isNotEmpty ||
                                                        m.paymentReference
                                                            .isNotEmpty))
                                                  GestureDetector(
                                                    onTap: () =>
                                                        _showPaymentProofDialog(
                                                      context,
                                                      m,
                                                    ),
                                                    child: Text(
                                                      'View Proof',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w900,
                                                        color: p.gold,
                                                        decoration:
                                                            TextDecoration
                                                                .underline,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            if (m.isPtClient &&
                                                m.ptFeePaid > 0) ...[
                                              const SizedBox(height: 3),
                                              Text(
                                                'Gym ${formatInr((m.feePaid - m.ptFeePaid).clamp(0, m.feePaid))} + PT ${formatInr(m.ptFeePaid)}',
                                                textAlign: TextAlign.right,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w500,
                                                  color: p.textSecondary,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                            ],
                                          ],
                                        ),
                                      ),

                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 5,
                                        ),
                                        child: Divider(
                                          height: 1,
                                          color: p.divider,
                                        ),
                                      ),

                                      // 4. Pending Due (always clearly visible)
                                      _MemberDetailRow(
                                        label: 'Pending Due',
                                        p: p,
                                        valueWidget: Text(
                                          m.hasDue
                                              ? '${formatInr(m.dueAmount)} Due'
                                              : '₹0',
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: m.hasDue
                                                ? p.danger
                                                : p.accent,
                                          ),
                                        ),
                                      ),

                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 5,
                                        ),
                                        child: Divider(
                                          height: 1,
                                          color: p.divider,
                                        ),
                                      ),

                                      // 5. Paid Date (full date & clock time)
                                      _MemberDetailRow(
                                        label: 'Paid Date',
                                        p: p,
                                        valueWidget: Text(
                                          m.joinedDate,
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ),

                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 5,
                                        ),
                                        child: Divider(
                                          height: 1,
                                          color: p.divider,
                                        ),
                                      ),

                                      // 6. Expiry / Renewal Due Date
                                      _MemberDetailRow(
                                        label: 'Expiry Date',
                                        p: p,
                                        valueWidget: Text(
                                          m.expiryDate,
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: m.daysLeft <= 5
                                                ? statusColor
                                                : p.textPrimary,
                                          ),
                                        ),
                                      ),

                                      // 7. Added By (only if non-empty)
                                      if (hasAddedBy) ...[
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 5,
                                          ),
                                          child: Divider(
                                            height: 1,
                                            color: p.divider,
                                          ),
                                        ),
                                        _MemberDetailRow(
                                          label: 'Added By',
                                          p: p,
                                          valueWidget: Text(
                                            m.addedByTrainer.trim(),
                                            textAlign: TextAlign.right,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: p.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),

                                // Action Buttons: Collect Due / Remind
                                if (m.hasDue) ...[
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          onTap: () {
                                            HapticFeedback.selectionClick();
                                            MemberWhatsAppService
                                                .sendDueReminder(
                                              context: context,
                                              gymName: gym.name,
                                              member: m,
                                            );
                                          },
                                          borderRadius:
                                              BorderRadius.circular(11),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 9,
                                            ),
                                            decoration: BoxDecoration(
                                              color: MemberWhatsAppService
                                                  .whatsappGreen
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(11),
                                              border: Border.all(
                                                color: MemberWhatsAppService
                                                    .whatsappGreen
                                                    .withValues(alpha: 0.28),
                                              ),
                                            ),
                                            child: const Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.chat_rounded,
                                                  size: 14,
                                                  color: MemberWhatsAppService
                                                      .whatsappGreen,
                                                ),
                                                SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    'Remind Due',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color:
                                                          MemberWhatsAppService
                                                              .whatsappGreen,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: InkWell(
                                          onTap: () =>
                                              _collectMemberDue(context, m),
                                          borderRadius:
                                              BorderRadius.circular(11),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 9,
                                            ),
                                            decoration: BoxDecoration(
                                              color: p.accent
                                                  .withValues(alpha: 0.13),
                                              borderRadius:
                                                  BorderRadius.circular(11),
                                              border: Border.all(
                                                color: p.accent
                                                    .withValues(alpha: 0.30),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons.check_circle_rounded,
                                                  size: 14,
                                                  color: p.accent,
                                                ),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    'Mark ${formatInr(m.dueAmount)} Paid',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: p.accent,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],

                                // Action Banner: Renew Expiring / Expired Plan
                                if (m.daysLeft <= 5) ...[
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.cardSubtle.withValues(
                                        alpha: 0.65,
                                      ),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: p.gold.withValues(alpha: 0.28),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            m.isExpired
                                                ? 'Membership expired'
                                                : 'Expires in ${m.daysLeft}d',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: m.isExpired
                                                  ? p.danger
                                                  : p.amber,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        InkWell(
                                          key: ValueKey('renew_member_${m.id}'),
                                          onTap: () => _showRenewMemberSheet(
                                            context,
                                            m,
                                            state,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 6.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: p.goldButton,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.autorenew_rounded,
                                                  size: 14,
                                                  color: p.onAccent,
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  'Renew Plan',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w900,
                                                    color: p.onAccent,
                                                  ),
                                                ),
                                              ],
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
                        );
                      }),
                        ],
                      ),
                    ),
                  ),
                ],
                ),
              );

              if (widget.embedded) return content;

              return Scaffold(
                backgroundColor: p.bg,
                body: SafeArea(child: content),
              );
            },
          );
        },
      ),
    );
  }
}

class _MemberDetailRow extends StatelessWidget {
  final String label;
  final Widget valueWidget;
  final AppPalette p;

  const _MemberDetailRow({
    required this.label,
    required this.valueWidget,
    required this.p,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: p.textMuted,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: valueWidget,
          ),
        ),
      ],
    );
  }
}

Future<void> showPartnerRenewMemberSheet(
  BuildContext context, {
  required GymMember member,
  required SmartGymState state,
}) {
  final p = AppPalette.of(context);
  HapticFeedback.selectionClick();
  final bloc = context.read<SmartGymBloc>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(minWidth: double.infinity),
    backgroundColor: p.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (sheetCtx) => AppTheme.ensureOwnerLight(
      sheetCtx,
      child: BlocProvider.value(
        value: bloc,
        child: _RenewMemberSheet(member: member, state: state),
      ),
    ),
  );
}

class _RenewMemberSheet extends StatefulWidget {
  final GymMember member;
  final SmartGymState state;

  const _RenewMemberSheet({
    required this.member,
    required this.state,
  });

  @override
  State<_RenewMemberSheet> createState() => _RenewMemberSheetState();
}

class _RenewMemberSheetState extends State<_RenewMemberSheet> {
  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  late List<GymFeePlan> _plans;
  late GymFeePlan _selectedPlan;
  late TextEditingController _feeCtrl;
  late TextEditingController _dueCtrl;
  late bool _isPt;
  String? _selectedTrainer;
  String _paymentMode = 'Cash';
  Uint8List? _proofBytes;
  String _proofBase64 = '';
  UpiProofExtraction _ocrExtraction = const UpiProofExtraction();
  String? _errorText;

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

  @override
  void initState() {
    super.initState();
    _plans = widget.state.currentGym.effectiveFeePlans;
    final lowerPlan = widget.member.planTitle.toLowerCase();
    _selectedPlan = _plans.firstWhere(
      (p) => p.name.toLowerCase() == lowerPlan,
      orElse: () => _plans.first,
    );
    _feeCtrl = TextEditingController(text: '${_selectedPlan.price}');
    _dueCtrl = TextEditingController(text: '0');
    _isPt = _selectedPlan.includesPt || widget.member.isPtClient;
    final trainers = widget.state.trainers;
    if (trainers.isNotEmpty) {
      final prev = widget.member.assignedTrainer;
      final selfName = widget.state.loggedInTrainerProfile?.name;
      _selectedTrainer = (prev != null && trainers.any((t) => t.name == prev))
          ? prev
          : ((selfName != null && trainers.any((t) => t.name == selfName))
              ? selfName
              : trainers.first.name);
    }
  }

  @override
  void dispose() {
    _feeCtrl.dispose();
    _dueCtrl.dispose();
    super.dispose();
  }

  void _selectPlan(GymFeePlan plan) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedPlan = plan;
      _feeCtrl.text = '${plan.price}';
      _isPt = plan.includesPt;
      _errorText = null;
    });
  }

  DateTime _computeNewExpiry(DateTime today) {
    final base = widget.member.daysLeft > 0
        ? today.add(Duration(days: widget.member.daysLeft))
        : today;
    return base.add(Duration(days: _selectedPlan.durationDays));
  }

  void _submit() {
    final fee = int.tryParse(_feeCtrl.text.trim()) ?? 0;
    final extraDue = int.tryParse(_dueCtrl.text.trim()) ?? 0;
    if (fee <= 0 && extraDue <= 0) {
      HapticFeedback.heavyImpact();
      setState(() => _errorText = 'Enter valid fee paid or due amount.');
      return;
    }

    final utr = _paymentMode == 'Online' ? _ocrExtraction.utr.trim() : '';
    if (_paymentMode == 'Online') {
      if (_proofBase64.isEmpty) {
        HapticFeedback.heavyImpact();
        setState(() {
          _errorText = 'Please upload UPI screenshot proof for Online renewal.';
        });
        return;
      }
      final refined = UpiProofOcrService.refineForExpectedAmount(
        _ocrExtraction,
        fee,
      );
      final audit = UpiProofOcrService.auditProof(
        extracted: refined,
        enteredAmount: fee,
        existingMembers: widget.state.members,
      );
      if (audit.isBlocked) {
        HapticFeedback.heavyImpact();
        setState(() => _errorText = audit.detail);
        return;
      }
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final newExpiry = _computeNewExpiry(today);
    final daysLeft = newExpiry.difference(today).inDays.clamp(1, 3650);
    final todayStr = GymMember.formatDateTimeLabel(now);
    final expiryStr = _formatDate(newExpiry);
    final trainerName = _isPt
        ? (_selectedTrainer ??
            (widget.state.trainers.isNotEmpty
                ? widget.state.trainers.first.name
                : null))
        : null;

    HapticFeedback.mediumImpact();
    context.read<SmartGymBloc>().add(
          RenewMemberPlanEvent(
            memberId: widget.member.id,
            planTitle: _selectedPlan.name,
            feePaid: fee,
            dueAmount: widget.member.dueAmount + extraDue,
            joinedDate: todayStr,
            expiryDate: expiryStr,
            daysLeft: daysLeft,
            isPtClient: _isPt,
            assignedTrainer: trainerName,
            paymentMode: _paymentMode,
            paymentReference: utr,
            paymentProofBase64: _paymentMode == 'Online' ? _proofBase64 : '',
          ),
        );

    final messenger = ScaffoldMessenger.of(context);
    final p = AppPalette.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: p.snackBg,
        content: Text(
          '✅ Renewed ${widget.member.respectfulName} (${_selectedPlan.name}) until $expiryStr',
          style: TextStyle(
            color: p.isDark ? AppTheme.accent : Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final newExpiry = _computeNewExpiry(today);
    final newDaysLeft = newExpiry.difference(today).inDays;
    final enteredFee = int.tryParse(_feeCtrl.text.trim()) ?? 0;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(context).viewInsets.bottom + 24,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: p.border,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: p.gold.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.autorenew_rounded,
                      color: p.gold,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Renew ${widget.member.respectfulName}',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          '${widget.member.planTitle} • ${widget.member.isExpired ? 'Expired' : '${widget.member.daysLeft}d left'}',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'SELECT RENEWAL PLAN',
                style: TextStyle(
                  color: p.textMuted,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _plans.map((plan) {
                  final selected = _selectedPlan.id == plan.id;
                  return ChoiceChip(
                    key: ValueKey('renew_plan_${plan.id}'),
                    label: Text(
                      '${plan.name} • ₹${plan.price}',
                      style: TextStyle(
                        color: selected ? p.onAccent : p.textSecondary,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    selected: selected,
                    selectedColor: p.goldButton,
                    backgroundColor: p.cardSubtle,
                    side: BorderSide(
                      color: selected ? p.goldButton : p.border,
                    ),
                    onSelected: (_) => _selectPlan(plan),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('renew_fee_input'),
                      controller: _feeCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                      onChanged: (_) => setState(() => _errorText = null),
                      decoration: InputDecoration(
                        prefixText: '₹ ',
                        labelText: 'Fee Collected',
                        filled: true,
                        fillColor: p.cardSubtle,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('renew_due_input'),
                      controller: _dueCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: InputDecoration(
                        prefixText: '₹ ',
                        labelText: 'Extra Due (Opt.)',
                        filled: true,
                        fillColor: p.cardSubtle,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (widget.member.hasDue) ...[
                const SizedBox(height: 8),
                Text(
                  'Existing unpaid due of ₹${widget.member.dueAmount} will be kept alongside any new due.',
                  style: TextStyle(
                    color: p.amber,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: p.cardSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Include Personal Training (PT)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Switch.adaptive(
                          value: _isPt,
                          activeThumbColor: p.goldButton,
                          onChanged: (v) => setState(() => _isPt = v),
                        ),
                      ],
                    ),
                    if (_isPt && widget.state.trainers.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: widget.state.trainers.map((t) {
                          final sel = _selectedTrainer == t.name;
                          return ChoiceChip(
                            label: Text(
                              t.name,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: sel ? p.onAccent : p.textSecondary,
                              ),
                            ),
                            selected: sel,
                            selectedColor: p.cyan,
                            backgroundColor: p.card,
                            side: BorderSide(
                              color: sel ? p.cyan : p.border,
                            ),
                            onSelected: (_) =>
                                setState(() => _selectedTrainer = t.name),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      key: const ValueKey('renew_mode_cash'),
                      label: const Center(child: Text('Cash')),
                      selected: _paymentMode == 'Cash',
                      selectedColor: p.accent,
                      labelStyle: TextStyle(
                        color: _paymentMode == 'Cash'
                            ? p.onAccent
                            : p.textSecondary,
                        fontWeight: FontWeight.w900,
                      ),
                      backgroundColor: p.cardSubtle,
                      side: BorderSide(
                        color: _paymentMode == 'Cash' ? p.accent : p.border,
                      ),
                      onSelected: (_) => setState(() {
                        _paymentMode = 'Cash';
                        _errorText = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChoiceChip(
                      key: const ValueKey('renew_mode_online'),
                      label: const Center(child: Text('Online / UPI')),
                      selected: _paymentMode == 'Online',
                      selectedColor: p.goldButton,
                      labelStyle: TextStyle(
                        color: _paymentMode == 'Online'
                            ? p.onAccent
                            : p.textSecondary,
                        fontWeight: FontWeight.w900,
                      ),
                      backgroundColor: p.cardSubtle,
                      side: BorderSide(
                        color:
                            _paymentMode == 'Online' ? p.goldButton : p.border,
                      ),
                      onSelected: (_) => setState(() {
                        _paymentMode = 'Online';
                        _errorText = null;
                      }),
                    ),
                  ),
                ],
              ),
              if (_paymentMode == 'Online') ...[
                const SizedBox(height: 10),
                UpiPaymentProofSection(
                  proofBytes: _proofBytes,
                  ocrExtraction: _ocrExtraction,
                  enteredAmount: enteredFee,
                  existingMembers: widget.state.members,
                  onProofSelected: (res) {
                    setState(() {
                      _proofBytes = res.bytes;
                      _proofBase64 = res.base64;
                      _ocrExtraction = res.ocr;
                      _errorText = null;
                    });
                  },
                  onError: (msg) => setState(() => _errorText = msg),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.gold.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: p.gold.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  'New Expiry: ${_formatDate(newExpiry)} ($newDaysLeft days validity)',
                  style: TextStyle(
                    color: p.gold,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 10),
                Text(
                  _errorText!,
                  style: TextStyle(
                    color: p.danger,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  key: const ValueKey('renew_submit_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: p.goldButton,
                    foregroundColor: p.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _submit,
                  icon: const Icon(Icons.check_circle_rounded, size: 19),
                  label: const Text(
                    'CONFIRM RENEWAL',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditMemberSheet extends StatefulWidget {
  final GymMember member;
  final SmartGymState state;

  const _EditMemberSheet({
    required this.member,
    required this.state,
  });

  @override
  State<_EditMemberSheet> createState() => _EditMemberSheetState();
}

class _EditMemberSheetState extends State<_EditMemberSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _weightCtrl;
  late String _gender;
  late bool _isPt;
  String? _selectedTrainer;
  String? _errorText;

  static const _genders = ['Male', 'Female', 'Transgender'];

  @override
  void initState() {
    super.initState();
    final m = widget.member;
    _nameCtrl = TextEditingController(text: m.name);
    final rawDigits = m.phone.replaceAll(RegExp(r'\D'), '');
    final tenDigits = rawDigits.length >= 10
        ? rawDigits.substring(rawDigits.length - 10)
        : rawDigits;
    _phoneCtrl = TextEditingController(text: tenDigits);
    _weightCtrl = TextEditingController(
      text: m.currentWeightKg.toStringAsFixed(1),
    );
    _gender = _genders.contains(m.genderLabel) ? m.genderLabel : 'Male';
    _isPt = m.isPtClient;
    _selectedTrainer = m.assignedTrainer ??
        (widget.state.trainers.isNotEmpty
            ? widget.state.trainers.first.name
            : null);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _weightCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final cleanName = GymMember.capitalizeName(_nameCtrl.text);
    final digits = _phoneCtrl.text.replaceAll(RegExp(r'\D'), '');
    final weight = double.tryParse(_weightCtrl.text.trim()) ??
        widget.member.currentWeightKg;

    if (cleanName.isEmpty) {
      setState(() => _errorText = 'Enter member name');
      return;
    }
    if (digits.length != 10) {
      setState(() => _errorText = 'Enter a valid 10-digit mobile number');
      return;
    }

    HapticFeedback.mediumImpact();
    context.read<SmartGymBloc>().add(
          UpdateGymMemberDetailsEvent(
            memberId: widget.member.id,
            name: cleanName,
            gender: _gender,
            phone: '+91$digits',
            isPtClient: _isPt,
            assignedTrainer: _isPt ? _selectedTrainer : null,
            currentWeightKg: weight.clamp(20.0, 300.0),
          ),
        );
    final p = AppPalette.light;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: p.accent,
        behavior: SnackBarBehavior.floating,
        content: Text(
          'Updated details for $cleanName',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (context) {
          final p = AppPalette.of(context);
          final trainerNames = <String>{
            for (final t in widget.state.trainers)
              if (t.name.trim().isNotEmpty) t.name.trim(),
            if (_selectedTrainer != null && _selectedTrainer!.trim().isNotEmpty)
              _selectedTrainer!.trim(),
          }.toList();

          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: p.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  Text(
                    'Edit Member Details',
                    style: TextStyle(
                      color: p.textPrimary,
                      fontSize: 17.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Fix name, mobile number, gender, or reassign PT trainer.',
                    style: TextStyle(
                      color: p.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const ValueKey('edit_member_name_input'),
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Full Name',
                      filled: true,
                      fillColor: p.bg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: p.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: p.border),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: const ValueKey('edit_member_phone_input'),
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          maxLength: 10,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          style: TextStyle(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            counterText: '',
                            prefixText: '+91 ',
                            prefixStyle: TextStyle(
                              color: p.gold,
                              fontWeight: FontWeight.w800,
                            ),
                            labelText: 'Mobile Number',
                            filled: true,
                            fillColor: p.bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                              borderSide: BorderSide(color: p.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                              borderSide: BorderSide(color: p.border),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: _weightCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: TextStyle(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Weight (kg)',
                            filled: true,
                            fillColor: p.bg,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                              borderSide: BorderSide(color: p.border),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                              borderSide: BorderSide(color: p.border),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _genders.map((g) {
                      final active = _gender == g;
                      return ChoiceChip(
                        label: Text(
                          g,
                          style: TextStyle(
                            color: active ? Colors.white : p.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        selected: active,
                        selectedColor: p.goldButton,
                        backgroundColor: p.bg,
                        side: BorderSide(color: active ? p.gold : p.border),
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _gender = g),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                      side: BorderSide(color: p.border),
                    ),
                    tileColor: p.bg,
                    activeThumbColor: p.gold,
                    title: Text(
                      'Personal Training (PT VIP)',
                      style: TextStyle(
                        color: p.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      _isPt
                          ? 'Assign or change personal trainer below'
                          : 'Regular floor membership',
                      style: TextStyle(color: p.textSecondary, fontSize: 11.5),
                    ),
                    value: _isPt,
                    onChanged: (v) => setState(() {
                      _isPt = v;
                      if (v &&
                          _selectedTrainer == null &&
                          trainerNames.isNotEmpty) {
                        _selectedTrainer = trainerNames.first;
                      }
                    }),
                  ),
                  if (_isPt && trainerNames.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: trainerNames.map((tName) {
                        final active = _selectedTrainer == tName;
                        return ChoiceChip(
                          label: Text(
                            tName,
                            style: TextStyle(
                              color: active ? Colors.white : p.textPrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          selected: active,
                          selectedColor: p.cyan,
                          backgroundColor: p.bg,
                          side: BorderSide(color: active ? p.cyan : p.border),
                          showCheckmark: false,
                          onSelected: (_) =>
                              setState(() => _selectedTrainer = tName),
                        );
                      }).toList(),
                    ),
                  ],
                  if (_errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _errorText!,
                      style: TextStyle(
                        color: p.danger,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 50,
                    child: ElevatedButton.icon(
                      key: const ValueKey('edit_member_save_btn'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: p.goldButton,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: _save,
                      icon: const Icon(Icons.check_circle_rounded, size: 19),
                      label: const Text(
                        'SAVE MEMBER CHANGES',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
