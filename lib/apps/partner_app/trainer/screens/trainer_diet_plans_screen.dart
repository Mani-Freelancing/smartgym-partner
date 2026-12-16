import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/services/member_whatsapp_service.dart';
import '../../../../domain/models/gym_member.dart';

class _DietSlot {
  final String label;
  final IconData icon;
  final Color color;
  final TextEditingController controller;
  final bool removable;

  _DietSlot({
    required this.label,
    required this.icon,
    required this.color,
    required String initialText,
    this.removable = false,
  }) : controller = TextEditingController(text: initialText);

  void dispose() => controller.dispose();
}

class _DietTemplateData {
  final String title;
  final String calories;
  final String protein;
  final String breakfast;
  final String lunch;
  final String preWorkout;
  final String dinner;
  final String hydration;

  const _DietTemplateData({
    required this.title,
    required this.calories,
    required this.protein,
    required this.breakfast,
    required this.lunch,
    required this.preWorkout,
    required this.dinner,
    required this.hydration,
  });
}

class TrainerDietPlansScreen extends StatefulWidget {
  final String gymName;
  final String coachName;
  final List<GymMember> ptClients;

  const TrainerDietPlansScreen({
    super.key,
    required this.gymName,
    required this.coachName,
    required this.ptClients,
  });

  static Future<void> open(
    BuildContext context, {
    required String gymName,
    required String coachName,
    required List<GymMember> ptClients,
  }) {
    HapticFeedback.selectionClick();
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TrainerDietPlansScreen(
          gymName: gymName,
          coachName: coachName,
          ptClients: ptClients,
        ),
      ),
    );
  }

  @override
  State<TrainerDietPlansScreen> createState() => _TrainerDietPlansScreenState();
}

class _TrainerDietPlansScreenState extends State<TrainerDietPlansScreen> {
  static const List<_DietTemplateData> _templates = [
    _DietTemplateData(
      title: 'Fat Loss Veg',
      calories: '1,750 kcal',
      protein: '115g',
      breakfast: '100g Paneer Bhurji + 2 Moong Dal Chilla',
      lunch: '150g Soya / Tofu + 1.5 Phulka + Green Salad',
      preWorkout: 'Black Coffee + 1 Banana',
      dinner: '1 Scoop Whey + Stir-Fry Veggies + Curd',
      hydration: '3.5L water daily · 8,000 steps',
    ),
    _DietTemplateData(
      title: 'Fat Loss Non-Veg',
      calories: '1,800 kcal',
      protein: '140g',
      breakfast: '4 Egg Whites + 2 Whole Eggs + 1 Toast',
      lunch: '180g Grilled Chicken + 120g Rice + Veggies',
      preWorkout: 'Black Coffee + 1 Apple',
      dinner: '180g Chicken / Fish + Cucumber Salad',
      hydration: '3.5L water daily · 8,000 steps',
    ),
    _DietTemplateData(
      title: 'Muscle Gain',
      calories: '2,650 kcal',
      protein: '155g',
      breakfast: '80g Oats + 1 Scoop Whey + Peanut Butter + Banana',
      lunch: '200g Chicken / Paneer + 200g Rice + Dal + Curd',
      preWorkout: '2 Slices Bread + Honey + Black Coffee',
      dinner: '200g Chicken / Eggs + 2 Rotis + Veggies',
      hydration: '4L water daily · 7–8h sleep',
    ),
    _DietTemplateData(
      title: 'Lean Recomp',
      calories: '2,150 kcal',
      protein: '145g',
      breakfast: '3 Whole Eggs + 3 Egg Whites + 50g Oats',
      lunch: '180g Chicken / Paneer + 150g Rice + Salad',
      preWorkout: '1 Scoop Whey + Handful of Almonds',
      dinner: '150g Grilled Protein + 2 Phulkas + Veggies',
      hydration: '3.5L water daily · Progressive overload',
    ),
  ];

  int _selectedTemplateIdx = 0;
  GymMember? _selectedClient;
  late final TextEditingController _kcalCtrl;
  late final TextEditingController _proteinCtrl;
  List<_DietSlot> _slots = [];
  bool _isDirty = false;
  bool _hasCustomSavedForClient = false;

  static String _prefsKey(String clientId) => 'pt_diet_plan_v1_$clientId';
  static String _templatePrefsKey(int idx) => 'pt_diet_template_v1_$idx';

  static IconData _iconForSlot(String label) {
    switch (label.toLowerCase()) {
      case 'breakfast':
        return Icons.wb_sunny_outlined;
      case 'lunch':
        return Icons.restaurant_outlined;
      case 'pre-workout':
        return Icons.bolt_rounded;
      case 'dinner':
        return Icons.nights_stay_outlined;
      case 'hydration & notes':
        return Icons.water_drop_outlined;
      default:
        return Icons.local_dining_rounded;
    }
  }

  static Color _colorForSlot(String label) {
    switch (label.toLowerCase()) {
      case 'breakfast':
        return const Color(0xFFD97706);
      case 'lunch':
        return const Color(0xFFB8860B);
      case 'pre-workout':
        return const Color(0xFF16A34A);
      case 'dinner':
        return const Color(0xFF4F46E5);
      case 'hydration & notes':
        return const Color(0xFF0284C7);
      default:
        return const Color(0xFFB8860B);
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedClient =
        widget.ptClients.isNotEmpty ? widget.ptClients.first : null;
    _kcalCtrl = TextEditingController();
    _proteinCtrl = TextEditingController();
    _loadTemplate(0);
    if (_selectedClient != null) {
      _loadSavedPlanForClient(_selectedClient!.id);
    } else {
      _loadSavedTemplate(0);
    }
  }

  void _disposeSlots() {
    for (final s in _slots) {
      s.dispose();
    }
    _slots = [];
  }

  void _loadTemplate(int idx) {
    _disposeSlots();
    final tpl = _templates[idx];
    _selectedTemplateIdx = idx;
    _kcalCtrl.text = tpl.calories;
    _proteinCtrl.text = tpl.protein;
    _slots = [
      _DietSlot(
        label: 'Breakfast',
        icon: _iconForSlot('Breakfast'),
        color: _colorForSlot('Breakfast'),
        initialText: tpl.breakfast,
      ),
      _DietSlot(
        label: 'Lunch',
        icon: _iconForSlot('Lunch'),
        color: _colorForSlot('Lunch'),
        initialText: tpl.lunch,
      ),
      _DietSlot(
        label: 'Pre-Workout',
        icon: _iconForSlot('Pre-Workout'),
        color: _colorForSlot('Pre-Workout'),
        initialText: tpl.preWorkout,
      ),
      _DietSlot(
        label: 'Dinner',
        icon: _iconForSlot('Dinner'),
        color: _colorForSlot('Dinner'),
        initialText: tpl.dinner,
      ),
      _DietSlot(
        label: 'Hydration & Notes',
        icon: _iconForSlot('Hydration & Notes'),
        color: _colorForSlot('Hydration & Notes'),
        initialText: tpl.hydration,
      ),
    ];
  }

  Future<void> _saveCurrentEdits() async {
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = <String, dynamic>{
        'templateIdx': _selectedTemplateIdx,
        'calories': _kcalCtrl.text.trim(),
        'protein': _proteinCtrl.text.trim(),
        'slots': _slots
            .map(
              (s) => {
                'label': s.label,
                'text': s.controller.text.trim(),
                'removable': s.removable,
              },
            )
            .toList(),
      };
      final key = _selectedClient != null
          ? _prefsKey(_selectedClient!.id)
          : _templatePrefsKey(_selectedTemplateIdx);
      await prefs.setString(key, jsonEncode(payload));
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _isDirty = false;
        if (_selectedClient != null) _hasCustomSavedForClient = true;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppPalette.of(context).accent,
          content: Text(
            _selectedClient != null
                ? 'Diet plan saved for ${_selectedClient!.name}.'
                : 'Template changes saved.',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    } catch (_) {
      // Ignore persistence failures in headless tests.
    }
  }

  Future<void> _loadSavedTemplate(int idx) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_templatePrefsKey(idx));
      if (!mounted || _selectedTemplateIdx != idx) return;
      if (raw == null || raw.isEmpty) {
        setState(() {
          _isDirty = false;
          _loadTemplate(idx);
        });
        return;
      }
      _applySavedJson(raw, fallbackIdx: idx, markClientSaved: false);
    } catch (_) {
      // Keep default template on parse error.
    }
  }

  void _applySavedJson(
    String raw, {
    required int fallbackIdx,
    required bool markClientSaved,
  }) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final tplIdx = ((map['templateIdx'] as num?)?.toInt() ?? fallbackIdx)
        .clamp(0, _templates.length - 1);
    final rawSlots = (map['slots'] as List<dynamic>?) ?? const [];
    setState(() {
      _selectedTemplateIdx = tplIdx;
      _kcalCtrl.text =
          (map['calories'] ?? _templates[tplIdx].calories) as String;
      _proteinCtrl.text =
          (map['protein'] ?? _templates[tplIdx].protein) as String;
      _disposeSlots();
      _slots = rawSlots.map((item) {
        final m = item as Map<String, dynamic>;
        final label = (m['label'] ?? 'Meal') as String;
        return _DietSlot(
          label: label,
          icon: _iconForSlot(label),
          color: _colorForSlot(label),
          initialText: (m['text'] ?? '') as String,
          removable: (m['removable'] ?? false) as bool,
        );
      }).toList();
      if (_slots.isEmpty) {
        _loadTemplate(tplIdx);
      }
      _isDirty = false;
      _hasCustomSavedForClient = markClientSaved;
    });
  }

  Future<void> _loadSavedPlanForClient(String clientId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey(clientId));
      if (!mounted || _selectedClient?.id != clientId) return;
      if (raw == null || raw.isEmpty) {
        setState(() {
          _hasCustomSavedForClient = false;
          _isDirty = false;
          _loadTemplate(_selectedTemplateIdx);
        });
        return;
      }
      _applySavedJson(raw, fallbackIdx: _selectedTemplateIdx, markClientSaved: true);
    } catch (_) {
      // Keep default template on parse error.
    }
  }

  Future<void> _selectClient(GymMember next) async {
    if (_selectedClient?.id == next.id) return;
    HapticFeedback.selectionClick();
    setState(() {
      _selectedClient = next;
      _isDirty = false;
    });
    await _loadSavedPlanForClient(next.id);
  }

  void _addCustomMealSlot() {
    final nameCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (ctx) => AppTheme.ensureOwnerLight(
        ctx,
        child: Builder(
          builder: (dCtx) {
            final dp = AppPalette.of(dCtx);
            return Dialog(
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 24,
              ),
              backgroundColor: dp.card,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(color: dp.border),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Add Meal Slot',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: dp.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      autofocus: true,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: dp.textPrimary,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Slot Name',
                        hintText: 'e.g. Post-Workout, Evening Snack',
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: dp.textMuted,
                        ),
                        filled: true,
                        fillColor: dp.bg,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: dp.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: dp.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: dp.gold),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              color: dp.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: dp.goldButton,
                            foregroundColor: dp.onAccent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () {
                            final title = nameCtrl.text.trim();
                            if (title.isEmpty) return;
                            setState(() {
                              _slots.add(
                                _DietSlot(
                                  label: title,
                                  icon: Icons.local_dining_rounded,
                                  color: dp.gold,
                                  initialText: '',
                                  removable: true,
                                ),
                              );
                              _isDirty = true;
                            });
                            Navigator.pop(ctx);
                          },
                          child: const Text(
                            'Add',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void _sharePlanToPtClient() {
    FocusManager.instance.primaryFocus?.unfocus();
    final client = _selectedClient;
    if (client == null) return;
    HapticFeedback.mediumImpact();

    final tpl = _templates[_selectedTemplateIdx];
    final kcal = _kcalCtrl.text.trim();
    final protein = _proteinCtrl.text.trim();
    final macroLine = [
      if (kcal.isNotEmpty) kcal,
      if (protein.isNotEmpty) '$protein Protein',
    ].join(' · ');

    final lines = _slots
        .where((s) => s.controller.text.trim().isNotEmpty)
        .map((s) => '*${s.label}:* ${s.controller.text.trim()}')
        .join('\n');

    final msg =
        'Hi ${client.respectfulName}! Here is your personalized *${tpl.title}* plan'
        '${macroLine.isNotEmpty ? ' · $macroLine' : ''}'
        ' from Coach ${widget.coachName} at *${widget.gymName}*:\n\n$lines';

    MemberWhatsAppService.launchMessage(
      context: context,
      phone: client.phone,
      message: msg,
    );
  }

  @override
  void dispose() {
    _kcalCtrl.dispose();
    _proteinCtrl.dispose();
    _disposeSlots();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppTheme.ensureOwnerLight(
      context,
      child: Builder(
        builder: (context) {
          final p = AppPalette.of(context);
          final client = _selectedClient;

          return Scaffold(
            backgroundColor: p.bg,
            appBar: AppBar(
              backgroundColor: p.bg,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              foregroundColor: p.textPrimary,
              centerTitle: true,
              title: Text(
                'PT Diet Plans',
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.2,
                  color: p.textPrimary,
                ),
              ),
              actions: [
                if (_isDirty)
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: TextButton(
                      style: TextButton.styleFrom(
                        backgroundColor: p.goldButton,
                        foregroundColor: p.onAccent,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      onPressed: _saveCurrentEdits,
                      child: const Text(
                        'Save',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            body: Column(
              children: [
                Expanded(
                  child: ListView(
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    children: [
                      // 1. PT Client Selector (or subtle status hint if 0 PT clients)
                      if (client != null) ...[
                        Row(
                          children: [
                            Text(
                              'PT Client',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: p.textSecondary,
                              ),
                            ),
                            const Spacer(),
                            if (_hasCustomSavedForClient)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 13,
                                    color: p.accent,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Saved for ${client.name}',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: p.accent,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: widget.ptClients.map((m) {
                              final sel = client.id == m.id;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: GestureDetector(
                                  onTap: () => _selectClient(m),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: sel ? p.goldButton : p.card,
                                      borderRadius: BorderRadius.circular(99),
                                      border: Border.all(
                                        color: sel ? p.goldButton : p.border,
                                      ),
                                    ),
                                    child: Text(
                                      '${m.name} · ${m.currentWeightKg} kg',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: sel
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: sel
                                            ? p.onAccent
                                            : p.textSecondary,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ] else ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: p.gold.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.workspace_premium_outlined,
                                size: 16,
                                color: p.gold,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Previewing templates · Assign a PT client to save & send.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      // 2. Starter Template Picker
                      Text(
                        'Base Template',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: p.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: List.generate(_templates.length, (idx) {
                            final t = _templates[idx];
                            final sel = idx == _selectedTemplateIdx;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _loadTemplate(idx);
                                    _isDirty = client != null;
                                  });
                                  if (client == null) {
                                    _loadSavedTemplate(idx);
                                  }
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 7.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: sel
                                        ? p.gold.withValues(alpha: 0.14)
                                        : p.card,
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color: sel ? p.gold : p.border,
                                    ),
                                  ),
                                  child: Text(
                                    t.title,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: sel
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: sel ? p.gold : p.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // 3. Editable Daily Targets Card
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: p.border),
                          boxShadow: p.cardShadow,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Daily Calories',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: p.textMuted,
                                    ),
                                  ),
                                  TextField(
                                    controller: _kcalCtrl,
                                    onChanged: (_) {
                                      if (!_isDirty) {
                                        setState(() => _isDirty = true);
                                      }
                                    },
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: p.textPrimary,
                                    ),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      border: InputBorder.none,
                                      contentPadding: EdgeInsets.only(top: 4),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(width: 1, height: 34, color: p.border),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Protein Target',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: p.textMuted,
                                    ),
                                  ),
                                  TextField(
                                    controller: _proteinCtrl,
                                    onChanged: (_) {
                                      if (!_isDirty) {
                                        setState(() => _isDirty = true);
                                      }
                                    },
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: p.gold,
                                    ),
                                    decoration: const InputDecoration(
                                      isDense: true,
                                      border: InputBorder.none,
                                      contentPadding: EdgeInsets.only(top: 4),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // 4. Structured Meal Schedule
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              client != null
                                  ? '${client.name}\'s Meal Schedule'
                                  : 'Meal Schedule',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: p.textSecondary,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: p.gold,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: _addCustomMealSlot,
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text(
                              'Add Slot',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: p.border),
                          boxShadow: p.cardShadow,
                        ),
                        child: Column(
                          children: List.generate(_slots.length, (idx) {
                            final slot = _slots[idx];
                            final isLast = idx == _slots.length - 1;
                            return Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    14,
                                    12,
                                    14,
                                    10,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 34,
                                        height: 34,
                                        margin: const EdgeInsets.only(top: 2),
                                        decoration: BoxDecoration(
                                          color: slot.color
                                              .withValues(alpha: 0.11),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Icon(
                                          slot.icon,
                                          size: 17,
                                          color: slot.color,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    slot.label,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: p.textSecondary,
                                                    ),
                                                  ),
                                                ),
                                                if (slot.removable)
                                                  InkWell(
                                                    onTap: () {
                                                      setState(() {
                                                        final removed =
                                                            _slots.removeAt(
                                                          idx,
                                                        );
                                                        removed.dispose();
                                                        _isDirty = true;
                                                      });
                                                    },
                                                    child: Icon(
                                                      Icons.close_rounded,
                                                      size: 16,
                                                      color: p.textMuted,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            TextField(
                                              controller: slot.controller,
                                              maxLines: null,
                                              onChanged: (_) {
                                                if (!_isDirty) {
                                                  setState(
                                                    () => _isDirty = true,
                                                  );
                                                }
                                              },
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                height: 1.35,
                                                color: p.textPrimary,
                                              ),
                                              decoration: InputDecoration(
                                                hintText: 'Tap to customize...',
                                                hintStyle: TextStyle(
                                                  fontSize: 13,
                                                  color: p.textMuted,
                                                ),
                                                isDense: true,
                                                border: InputBorder.none,
                                                contentPadding:
                                                    const EdgeInsets.only(
                                                  top: 4,
                                                  bottom: 2,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (!isLast)
                                  Divider(
                                    height: 1,
                                    indent: 60,
                                    endIndent: 14,
                                    color: p.border,
                                  ),
                              ],
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),

                // Sticky Send Bar (ONLY shown when a PT Client exists, full width!)
                if (client != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    decoration: BoxDecoration(
                      color: p.card,
                      border: Border(top: BorderSide(color: p.border)),
                      boxShadow: [
                        BoxShadow(
                          color:
                              const Color(0xFF9C7020).withValues(alpha: 0.06),
                          blurRadius: 16,
                          offset: const Offset(0, -4),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      top: false,
                      child: SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: p.goldButton,
                            foregroundColor: p.onAccent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: _sharePlanToPtClient,
                          icon: const Icon(Icons.chat_rounded, size: 18),
                          label: Text(
                            'Send to ${client.name} on WhatsApp',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
