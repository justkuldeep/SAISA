import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/attendance_service.dart';
import '../../models/attendance_model.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';

class StudentAttendanceScreen extends StatefulWidget {
  /// 0 = Theory, 1 = Lab
  final int initialTab;
  const StudentAttendanceScreen({super.key, this.initialTab = 0});

  @override
  State<StudentAttendanceScreen> createState() =>
      _StudentAttendanceScreenState();
}

class _StudentAttendanceScreenState extends State<StudentAttendanceScreen>
    with SingleTickerProviderStateMixin {
  final _service = AttendanceService();
  late TabController _tabCtrl;

  SubjectAttendanceData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.getMySubjectAttendance();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBarWithNotifications(title: 'My Attendance'),
      body: Column(
        children: [
          // ── Overall summary bar ──────────────────────────────────────────
          if (_data != null) _OverallBar(data: _data!),

          // ── Tab bar ──────────────────────────────────────────────────────
          Container(
            color: AppTheme.surfaceDark,
            child: TabBar(
              controller: _tabCtrl,
              indicatorColor: AppTheme.primary,
              labelColor: AppTheme.primary,
              unselectedLabelColor: AppTheme.textMuted,
              tabs: [
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.menu_book_rounded, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        _data != null
                            ? 'Theory (${_data!.theory.length})'
                            : 'Theory',
                      ),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.science_rounded, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        _data != null
                            ? 'Lab (${_data!.practical.length})'
                            : 'Lab',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Content ──────────────────────────────────────────────────────
          Expanded(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: LoadingShimmer(itemCount: 6, itemHeight: 80),
                  )
                : _error != null
                    ? _ErrorView(error: _error!, onRetry: _load)
                    : _data == null
                        ? const SizedBox.shrink()
                        : TabBarView(
                            controller: _tabCtrl,
                            children: [
                              // Theory tab
                              _SubjectList(
                                subjects: _data!.theory,
                                overall: _data!.overallTheory,
                                classType: 'theory',
                                onRefresh: _load,
                              ),
                              // Lab tab
                              _SubjectList(
                                subjects: _data!.practical,
                                overall: _data!.overallPractical,
                                classType: 'practical',
                                onRefresh: _load,
                              ),
                            ],
                          ),
          ),
        ],
      ),
    );
  }
}

// ── Overall summary bar ───────────────────────────────────────────────────────

class _OverallBar extends StatelessWidget {
  final SubjectAttendanceData data;
  const _OverallBar({required this.data});

  @override
  Widget build(BuildContext context) {
    final pct = data.overall.percentage;
    final color = pct >= 75
        ? AppTheme.success
        : pct >= 60
            ? AppTheme.warning
            : AppTheme.error;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: AppTheme.surfaceDark,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$pct% overall attendance',
                  style: TextStyle(
                      color: color, fontSize: 16, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${data.overall.present} present / ${data.overall.total} total',
                  style:
                      const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          _Pill('T', '${data.overallTheory.percentage}%', AppTheme.primary),
          const SizedBox(width: 8),
          _Pill(
              'L', '${data.overallPractical.percentage}%', AppTheme.secondary),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _Pill(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$label: $value',
        style:
            TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

// ── Subject list (one tab) ────────────────────────────────────────────────────

class _SubjectList extends StatelessWidget {
  final List<SubjectStat> subjects;
  final AttendanceStat overall;
  final String classType;
  final Future<void> Function() onRefresh;

  const _SubjectList({
    required this.subjects,
    required this.overall,
    required this.classType,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    if (subjects.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              classType == 'theory'
                  ? Icons.menu_book_outlined
                  : Icons.science_outlined,
              color: AppTheme.textMuted,
              size: 64,
            ),
            const SizedBox(height: 16),
            Text(
              'No ${classType == 'theory' ? 'theory' : 'lab'} records yet',
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
          ],
        ),
      );
    }

    // Below-75% warning
    final below = subjects.where((s) => s.isBelowThreshold).toList();

    return RefreshIndicator(
      onRefresh: onRefresh,
      color: AppTheme.primary,
      backgroundColor: AppTheme.cardDark,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Overall for this type
          _TypeOverallCard(overall: overall, classType: classType),
          const SizedBox(height: 12),

          // Warning banner
          if (below.isNotEmpty) ...[
            _WarningBanner(subjects: below),
            const SizedBox(height: 12),
          ],

          // Subject cards
          ...subjects.map((s) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _SubjectCard(subject: s, onChanged: onRefresh),
              )),
        ],
      ),
    );
  }
}

// ── Type overall card ─────────────────────────────────────────────────────────

class _TypeOverallCard extends StatelessWidget {
  final AttendanceStat overall;
  final String classType;
  const _TypeOverallCard({required this.overall, required this.classType});

  @override
  Widget build(BuildContext context) {
    final isTheory = classType == 'theory';
    final color = isTheory ? AppTheme.primary : AppTheme.secondary;
    final pct = overall.percentage;
    final barColor = pct >= 75
        ? AppTheme.success
        : pct >= 60
            ? AppTheme.warning
            : AppTheme.error;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isTheory ? Icons.menu_book_rounded : Icons.science_rounded,
              color: color,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isTheory ? 'Theory Overall' : 'Lab Overall',
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: pct / 100,
                    backgroundColor: barColor.withValues(alpha: 0.15),
                    valueColor: AlwaysStoppedAnimation(barColor),
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${overall.present} present / ${overall.total} total',
                  style:
                      const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '$pct%',
            style: TextStyle(
                color: barColor, fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

// ── Warning banner ────────────────────────────────────────────────────────────

class _WarningBanner extends StatelessWidget {
  final List<SubjectStat> subjects;
  const _WarningBanner({required this.subjects});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded,
              color: AppTheme.warning, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '⚠ Below 75%: ${subjects.map((s) => s.subject).join(', ')}. '
              'Attend regularly to avoid debarment.',
              style: const TextStyle(color: AppTheme.warning, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Subject card (expandable) ─────────────────────────────────────────────────

class _SubjectCard extends StatefulWidget {
  final SubjectStat subject;
  final Future<void> Function() onChanged;
  const _SubjectCard({required this.subject, required this.onChanged});

  @override
  State<_SubjectCard> createState() => _SubjectCardState();
}

class _SubjectCardState extends State<_SubjectCard>
    with SingleTickerProviderStateMixin {
  final _service = AttendanceService();
  bool _expanded = false;
  late AnimationController _animCtrl;
  late Animation<double> _expandAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 250));
    _expandAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    if (_expanded) {
      _animCtrl.forward();
    } else {
      _animCtrl.reverse();
    }
  }

  /// Attendance Issue Solver — let the student raise a request for an absent
  /// class with a reason, without physically meeting the faculty.
  Future<void> _requestAttendance(SubjectRecord record) async {
    final reasonCtrl = TextEditingController();
    final dateStr = DateFormat('EEE, dd MMM yyyy').format(record.date.toLocal());

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Request Attendance',
            style: TextStyle(color: AppTheme.textPrimary, fontSize: 17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.subject.subject} '
              '(${widget.subject.classType == 'practical' ? 'Lab' : 'Theory'})',
              style: const TextStyle(
                  color: AppTheme.textPrimary, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(dateStr,
                style: const TextStyle(
                    color: AppTheme.textMuted, fontSize: 12)),
            const SizedBox(height: 14),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              maxLength: 500,
              style: const TextStyle(color: AppTheme.textPrimary),
              decoration: const InputDecoration(
                labelText: 'Reason *',
                hintText: 'e.g. I was present but not marked / medical leave',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Submit')),
        ],
      ),
    );
    if (confirmed != true) return;

    final reason = reasonCtrl.text.trim();
    if (reason.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Please provide a reason.'),
              backgroundColor: AppTheme.warning),
        );
      }
      return;
    }

    try {
      await _service.submitClassVerificationRequest(
        subject: widget.subject.subject,
        classType: widget.subject.classType,
        date: record.date.toIso8601String(),
        reason: reason,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Request sent to faculty for review.'),
              backgroundColor: AppTheme.success),
        );
        await widget.onChanged();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(e.toString()), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.subject;
    final isLab = s.classType == 'practical';
    final color = isLab ? AppTheme.secondary : AppTheme.primary;
    final pct = s.percentage;
    final barColor = pct >= 75
        ? AppTheme.success
        : pct >= 60
            ? AppTheme.warning
            : AppTheme.error;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: s.isBelowThreshold
              ? AppTheme.warning.withValues(alpha: 0.4)
              : AppTheme.borderDark,
        ),
      ),
      child: Column(
        children: [
          // ── Header row ──────────────────────────────────────────────────
          InkWell(
            onTap: _toggle,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  // Subject icon
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isLab ? Icons.science_rounded : Icons.menu_book_rounded,
                      color: color,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Subject name + progress bar
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.subject,
                                style: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (s.isBelowThreshold)
                              Container(
                                margin: const EdgeInsets.only(left: 6),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color:
                                      AppTheme.warning.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text('Low',
                                    style: TextStyle(
                                        color: AppTheme.warning,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: pct / 100,
                            backgroundColor: barColor.withValues(alpha: 0.15),
                            valueColor: AlwaysStoppedAnimation(barColor),
                            minHeight: 5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${s.present} present · ${s.absent} absent · ${s.total} total',
                          style: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),

                  // Percentage + chevron
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '$pct%',
                        style: TextStyle(
                          color: barColor,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      AnimatedRotation(
                        turns: _expanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 250),
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppTheme.textMuted,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // ── Expanded records ─────────────────────────────────────────────
          SizeTransition(
            sizeFactor: _expandAnim,
            child: Column(
              children: [
                const Divider(height: 1, color: AppTheme.borderDark),
                // Stats row + miss calculator
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          _StatBadge('Present', s.present, AppTheme.success),
                          const SizedBox(width: 8),
                          _StatBadge('Absent', s.absent, AppTheme.error),
                          const SizedBox(width: 8),
                          if (s.late > 0)
                            _StatBadge('Late', s.late, AppTheme.warning),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _MissCalculator(subject: s),
                    ],
                  ),
                ),
                const Divider(height: 1, color: AppTheme.borderDark),
                // Records list
                if (s.records.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No records',
                        style: TextStyle(color: AppTheme.textMuted)),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    itemCount: s.records.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: AppTheme.borderDark),
                    itemBuilder: (_, i) => _RecordRow(
                      record: s.records[i],
                      onRequest: s.records[i].canRequest
                          ? () => _requestAttendance(s.records[i])
                          : null,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MissCalculator extends StatelessWidget {
  final SubjectStat subject;
  const _MissCalculator({required this.subject});

  /// How many more classes can be missed while staying at/above 75%?
  /// Formula: floor((present - 0.75 * total) / 0.75)
  /// i.e. solve for x: (present) / (total + x) >= 0.75
  /// => x <= present/0.75 - total
  int get _canMiss {
    final canSkip = (subject.present / 0.75 - subject.total).floor();
    return canSkip < 0 ? 0 : canSkip;
  }

  /// How many consecutive classes must be attended to reach 75%?
  /// Solve: (present + x) / (total + x) >= 0.75
  /// => x >= (0.75*total - present) / 0.25
  int get _mustAttend {
    final needed = ((0.75 * subject.total - subject.present) / 0.25).ceil();
    return needed < 0 ? 0 : needed;
  }

  @override
  Widget build(BuildContext context) {
    final pct = subject.percentage;
    final isSafe = pct >= 75;

    if (isSafe) {
      final miss = _canMiss;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.success.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.success.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            const Icon(Icons.check_circle_outline_rounded,
                color: AppTheme.success, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                miss == 0
                    ? 'You are exactly at 75%. Do not miss any more classes.'
                    : 'You can miss $miss more class${miss == 1 ? '' : 'es'} and still stay above 75%.',
                style: const TextStyle(color: AppTheme.success, fontSize: 12),
              ),
            ),
          ],
        ),
      );
    } else {
      final must = _mustAttend;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.error.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.error.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded,
                color: AppTheme.error, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Attend $must consecutive class${must == 1 ? '' : 'es'} without absence to reach 75%.',
                style: const TextStyle(color: AppTheme.error, fontSize: 12),
              ),
            ),
          ],
        ),
      );
    }
  }
}

class _StatBadge extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  const _StatBadge(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $value',
        style:
            TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _RecordRow extends StatelessWidget {
  final SubjectRecord record;

  /// Non-null when the student is allowed to raise an attendance request for
  /// this (absent, unverified) record.
  final VoidCallback? onRequest;

  const _RecordRow({required this.record, this.onRequest});

  @override
  Widget build(BuildContext context) {
    final dateStr =
        DateFormat('EEE, dd MMM yyyy').format(record.date.toLocal());
    final statusColor = record.status == 'present'
        ? AppTheme.success
        : record.status == 'late'
            ? AppTheme.warning
            : AppTheme.error;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          // Date dot
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: statusColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(dateStr,
                    style: const TextStyle(
                        color: AppTheme.textPrimary, fontSize: 13)),
                if (record.remarks.isNotEmpty)
                  Text(record.remarks,
                      style: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 11)),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (record.verified)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(Icons.verified_rounded,
                      color: AppTheme.success, size: 14),
                ),
              StatusChip(status: record.status, fontSize: 11),
              const SizedBox(width: 6),
              _RequestAction(record: record, onRequest: onRequest),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shows either a "Request" button (absent, no active request) or a small
/// pending/approved/rejected pill reflecting the issue-solver state.
class _RequestAction extends StatelessWidget {
  final SubjectRecord record;
  final VoidCallback? onRequest;
  const _RequestAction({required this.record, this.onRequest});

  @override
  Widget build(BuildContext context) {
    switch (record.verificationStatus) {
      case 'pending':
        return _pill('Pending', AppTheme.warning, Icons.hourglass_top_rounded);
      case 'approved':
        return _pill('Approved', AppTheme.success, Icons.check_circle_rounded);
      case 'rejected':
        // Allow re-request after a rejection.
        return onRequest != null
            ? _requestButton(context)
            : _pill('Rejected', AppTheme.error, Icons.cancel_rounded);
      default:
        if (onRequest == null) return const SizedBox.shrink();
        return _requestButton(context);
    }
  }

  Widget _requestButton(BuildContext context) {
    return InkWell(
      onTap: onRequest,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppTheme.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.primary.withValues(alpha: 0.4)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.flag_outlined, color: AppTheme.primary, size: 13),
            SizedBox(width: 4),
            Text('Request',
                style: TextStyle(
                    color: AppTheme.primary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  Widget _pill(String label, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  color: color, fontSize: 11, fontWeight: FontWeight.w600)),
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
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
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
          ],
        ),
      ),
    );
  }
}
