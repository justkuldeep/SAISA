import 'package:flutter/material.dart';
import '../../services/insights_service.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../core/theme/app_theme.dart';

class CoordinatorRiskScreen extends StatefulWidget {
  const CoordinatorRiskScreen({super.key});

  @override
  State<CoordinatorRiskScreen> createState() => _CoordinatorRiskScreenState();
}

class _CoordinatorRiskScreenState extends State<CoordinatorRiskScreen>
    with SingleTickerProviderStateMixin {
  final _service = InsightsService();
  late TabController _tabCtrl;

  RiskReport? _report;
  bool _loading = true;
  bool _triggering = false;
  String? _error;

  static const _tabs = ['All', 'Critical', 'Warning', 'Caution'];

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: _tabs.length, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await _service.getRiskReport();
      setState(() {
        _report = report;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _triggerJob() async {
    setState(() => _triggering = true);
    try {
      final count = await _service.triggerRiskJob();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Risk scan complete. $count notification${count == 1 ? '' : 's'} sent.'),
          backgroundColor: AppTheme.success,
        ));
        _load();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString()),
          backgroundColor: AppTheme.error,
        ));
      }
    } finally {
      if (mounted) setState(() => _triggering = false);
    }
  }

  List<StudentRisk> _filtered(String tab) {
    final all = _report?.students ?? [];
    switch (tab) {
      case 'Critical':
        return all.where((s) => s.overallRiskLevel == 'critical').toList();
      case 'Warning':
        return all.where((s) => s.overallRiskLevel == 'warning').toList();
      case 'Caution':
        return all.where((s) => s.overallRiskLevel == 'caution').toList();
      default:
        return all;
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _report?.summary;

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBarWithNotifications(
        title: 'Attendance Risk Report',
        actions: [
          IconButton(
            icon: _triggering
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppTheme.primary),
                  )
                : const Icon(Icons.refresh_rounded, size: 20),
            tooltip: 'Run risk scan now',
            onPressed: _triggering ? null : _triggerJob,
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Summary cards ────────────────────────────────────────────────
          if (summary != null && !_loading)
            Container(
              color: AppTheme.surfaceDark,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  _SummaryPill('Critical', summary.critical, AppTheme.error),
                  const SizedBox(width: 8),
                  _SummaryPill('Warning', summary.warning, AppTheme.warning),
                  const SizedBox(width: 8),
                  _SummaryPill('Caution', summary.caution, AppTheme.info),
                  const Spacer(),
                  Text(
                    '${summary.total} students',
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 12),
                  ),
                ],
              ),
            ),

          // ── Tabs ─────────────────────────────────────────────────────────
          Container(
            color: AppTheme.surfaceDark,
            child: TabBar(
              controller: _tabCtrl,
              indicatorColor: AppTheme.primary,
              labelColor: AppTheme.primary,
              unselectedLabelColor: AppTheme.textMuted,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: _tabs.map((t) {
                final count = summary == null ? null : _filtered(t).length;
                return Tab(
                  child: Text(count != null && t != 'All' ? '$t ($count)' : t),
                );
              }).toList(),
            ),
          ),

          // ── Content ──────────────────────────────────────────────────────
          Expanded(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: LoadingShimmer(itemCount: 5, itemHeight: 100),
                  )
                : _error != null
                    ? _ErrorView(error: _error!, onRetry: _load)
                    : TabBarView(
                        controller: _tabCtrl,
                        children: _tabs
                            .map(
                                (t) => _StudentRiskList(students: _filtered(t)))
                            .toList(),
                      ),
          ),
        ],
      ),
    );
  }
}

// ── Summary pill ──────────────────────────────────────────────────────────────

class _SummaryPill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  const _SummaryPill(this.label, this.count, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text('$count $label',
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ── Student risk list ─────────────────────────────────────────────────────────

class _StudentRiskList extends StatelessWidget {
  final List<StudentRisk> students;
  const _StudentRiskList({required this.students});

  @override
  Widget build(BuildContext context) {
    if (students.isEmpty) {
      return const Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.verified_user_outlined,
              color: AppTheme.textMuted, size: 56),
          SizedBox(height: 12),
          Text('No students in this category',
              style: TextStyle(color: AppTheme.textSecondary)),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: () async {},
      color: AppTheme.primary,
      backgroundColor: AppTheme.cardDark,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: students.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _StudentRiskCard(student: students[i]),
      ),
    );
  }
}

// ── Student risk card ─────────────────────────────────────────────────────────

class _StudentRiskCard extends StatefulWidget {
  final StudentRisk student;
  const _StudentRiskCard({required this.student});

  @override
  State<_StudentRiskCard> createState() => _StudentRiskCardState();
}

class _StudentRiskCardState extends State<_StudentRiskCard> {
  bool _expanded = false;

  Color get _levelColor {
    switch (widget.student.overallRiskLevel) {
      case 'critical':
        return AppTheme.error;
      case 'warning':
        return AppTheme.warning;
      case 'caution':
        return AppTheme.info;
      default:
        return AppTheme.success;
    }
  }

  IconData get _levelIcon {
    switch (widget.student.overallRiskLevel) {
      case 'critical':
        return Icons.error_outline_rounded;
      case 'warning':
        return Icons.warning_amber_rounded;
      case 'caution':
        return Icons.info_outline_rounded;
      default:
        return Icons.check_circle_outline_rounded;
    }
  }

  String get _levelLabel =>
      widget.student.overallRiskLevel[0].toUpperCase() +
      widget.student.overallRiskLevel.substring(1);

  @override
  Widget build(BuildContext context) {
    final s = widget.student;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _levelColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          // ── Header ──────────────────────────────────────────────────────
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  // Avatar
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _levelColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Center(
                      child: Text(
                        s.name.isNotEmpty ? s.name[0].toUpperCase() : 'S',
                        style: TextStyle(
                            color: _levelColor,
                            fontSize: 16,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.name,
                              style: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Row(children: [
                            if (s.enrollmentNumber != null) ...[
                              Text(s.enrollmentNumber!,
                                  style: const TextStyle(
                                      color: AppTheme.textMuted, fontSize: 11)),
                              const SizedBox(width: 8),
                            ],
                            if (s.semester != null)
                              Text('Sem ${s.semester}',
                                  style: const TextStyle(
                                      color: AppTheme.textMuted, fontSize: 11)),
                          ]),
                        ]),
                  ),
                  // Risk badge
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: _levelColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border:
                          Border.all(color: _levelColor.withValues(alpha: 0.3)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(_levelIcon, color: _levelColor, size: 12),
                      const SizedBox(width: 4),
                      Text(_levelLabel,
                          style: TextStyle(
                              color: _levelColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: const Icon(Icons.keyboard_arrow_down_rounded,
                        color: AppTheme.textMuted, size: 20),
                  ),
                ],
              ),
            ),
          ),

          // ── At-risk subjects ─────────────────────────────────────────────
          if (_expanded && s.atRiskSubjects.isNotEmpty) ...[
            const Divider(height: 1, color: AppTheme.borderDark),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('At-Risk Subjects',
                      style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500)),
                  const SizedBox(height: 10),
                  ...s.atRiskSubjects
                      .map((sub) => _SubjectRiskRow(subject: sub)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Subject risk row ──────────────────────────────────────────────────────────

class _SubjectRiskRow extends StatelessWidget {
  final SubjectRisk subject;
  const _SubjectRiskRow({required this.subject});

  Color get _color {
    switch (subject.riskLevel) {
      case 'critical':
        return AppTheme.error;
      case 'warning':
        return AppTheme.warning;
      default:
        return AppTheme.info;
    }
  }

  String get _hint {
    if (subject.riskLevel == 'critical') {
      return 'Needs ${subject.mustAttend} more to recover';
    } else if (subject.riskLevel == 'warning') {
      return 'Next absence breaches 75%';
    }
    return 'Can miss ${subject.canMiss} more class${subject.canMiss == 1 ? '' : 'es'}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.bgDark,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          // Type icon
          Icon(
            subject.classType == 'practical'
                ? Icons.science_rounded
                : Icons.menu_book_rounded,
            color: _color,
            size: 14,
          ),
          const SizedBox(width: 8),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(subject.subject,
                  style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text(_hint, style: TextStyle(color: _color, fontSize: 11)),
            ]),
          ),
          // Percentage badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: _color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text('${subject.currentPct}%',
                style: TextStyle(
                    color: _color, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ── Error view ────────────────────────────────────────────────────────────────

class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _ErrorView({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.error_outline, color: AppTheme.error, size: 52),
          const SizedBox(height: 14),
          Text(error,
              style: const TextStyle(color: AppTheme.textSecondary),
              textAlign: TextAlign.center),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
          ),
        ]),
      ),
    );
  }
}
