import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/report_service.dart';
import '../../models/report_model.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';

/// Consolidated attendance report. If [studentId] is null, loads the logged-in
/// student's own report; otherwise (faculty/coordinator) loads that student's.
class StudentReportScreen extends StatefulWidget {
  final String? studentId;
  const StudentReportScreen({super.key, this.studentId});

  @override
  State<StudentReportScreen> createState() => _StudentReportScreenState();
}

class _StudentReportScreenState extends State<StudentReportScreen> {
  final _service = ReportService();
  StudentReport? _report;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = widget.studentId == null
          ? await _service.getMyReport()
          : await _service.getStudentReport(widget.studentId!);
      if (!mounted) return;
      setState(() {
        _report = r;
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

  static Color pctColor(int pct) => pct >= 75
      ? AppTheme.success
      : pct >= 60
          ? AppTheme.warning
          : AppTheme.error;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(title: const Text('Attendance Report')),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: LoadingShimmer(itemCount: 6, itemHeight: 90),
            )
          : _error != null
              ? _ErrorView(error: _error!, onRetry: _load)
              : _report == null
                  ? const SizedBox.shrink()
                  : RefreshIndicator(
                      onRefresh: _load,
                      color: AppTheme.primary,
                      backgroundColor: AppTheme.cardDark,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: _buildSections(_report!),
                      ),
                    ),
    );
  }

  List<Widget> _buildSections(StudentReport r) {
    return [
      _header(r),
      const SizedBox(height: 14),
      _overallRow(r),
      const SizedBox(height: 14),
      if (r.anomaly.isAnomaly) ...[
        _anomalyBanner(r.anomaly),
        const SizedBox(height: 14),
      ],
      _sectionTitle('Class Attendance — Theory'),
      ...r.classSection.theory.map(_subjectCard),
      if (r.classSection.theory.isEmpty) _emptyNote('No theory records'),
      const SizedBox(height: 14),
      _sectionTitle('Class Attendance — Lab'),
      ...r.classSection.practical.map(_subjectCard),
      if (r.classSection.practical.isEmpty) _emptyNote('No lab records'),
      const SizedBox(height: 14),
      _sectionTitle('Activity Attendance'),
      _activitySummary(r.activity),
      ...r.activity.events.map(_eventTile),
      if (r.activity.events.isEmpty) _emptyNote('No activity records'),
      const SizedBox(height: 14),
      _sectionTitle('Attendance Issues'),
      _issuesSummary(r.issues),
      ...r.issues.items.map(_issueTile),
      if (r.issues.items.isEmpty) _emptyNote('No attendance requests raised'),
      const SizedBox(height: 24),
      Center(
        child: Text(
          'Generated ${DateFormat('dd MMM yyyy, hh:mm a').format(r.generatedAt.toLocal())}',
          style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
        ),
      ),
      const SizedBox(height: 24),
    ];
  }

  // ── Header ────────────────────────────────────────────────────────────────
  Widget _header(StudentReport r) {
    final s = r.student;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primary, AppTheme.primaryDark],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Center(
              child: Text(
                s.name.isNotEmpty ? s.name[0].toUpperCase() : 'S',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  [
                    if (s.enrollmentNumber != null) s.enrollmentNumber,
                    if (s.semester != null) 'Sem ${s.semester}',
                    if (s.branch != null) s.branch,
                  ].whereType<String>().join('  ·  '),
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Overall stat row ────────────────────────────────────────────────────────
  Widget _overallRow(StudentReport r) {
    return Row(
      children: [
        _statCard('Overall', r.overall.percentage,
            '${r.overall.present}/${r.overall.total}'),
        const SizedBox(width: 10),
        _statCard('Class', r.classSection.overall.percentage,
            '${r.classSection.overall.present}/${r.classSection.overall.total}'),
        const SizedBox(width: 10),
        _statCard('Activity', r.activity.overall.percentage,
            '${r.activity.overall.present}/${r.activity.overall.total}'),
      ],
    );
  }

  Widget _statCard(String label, int pct, String sub) {
    final color = pctColor(pct);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Text('$pct%',
                style: TextStyle(
                    color: color, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 12)),
            Text(sub,
                style: const TextStyle(
                    color: AppTheme.textMuted, fontSize: 10)),
          ],
        ),
      ),
    );
  }

  // ── Anomaly banner ──────────────────────────────────────────────────────────
  Widget _anomalyBanner(ReportAnomaly a) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.warning.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.report_problem_rounded,
              color: AppTheme.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Anomaly Detected',
                    style: TextStyle(
                        color: AppTheme.warning,
                        fontWeight: FontWeight.w700,
                        fontSize: 14)),
                const SizedBox(height: 4),
                Text(a.explanation ?? '',
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Subject card ────────────────────────────────────────────────────────────
  Widget _subjectCard(ReportSubject s) {
    final color = pctColor(s.percentage);
    final riskColor = _riskColor(s.riskLevel);
    final hint = s.percentage >= 75
        ? (s.canMiss == 0
            ? 'At the limit — do not miss any more.'
            : 'Can miss ${s.canMiss} more class${s.canMiss == 1 ? '' : 'es'}.')
        : 'Attend ${s.mustAttend} more in a row to reach 75%.';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(s.subject,
                    style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: riskColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(s.riskLevel.toUpperCase(),
                    style: TextStyle(
                        color: riskColor,
                        fontSize: 9,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),
              Text('${s.percentage}%',
                  style: TextStyle(
                      color: color,
                      fontSize: 18,
                      fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: s.percentage / 100,
              backgroundColor: color.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation(color),
              minHeight: 5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${s.present} present · ${s.absent} absent · ${s.total} total',
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 2),
          Text(hint,
              style: TextStyle(color: color, fontSize: 11)),
        ],
      ),
    );
  }

  Color _riskColor(String level) {
    switch (level) {
      case 'critical':
        return AppTheme.error;
      case 'warning':
        return AppTheme.warning;
      case 'caution':
        return AppTheme.secondary;
      default:
        return AppTheme.success;
    }
  }

  // ── Activity ────────────────────────────────────────────────────────────────
  Widget _activitySummary(ReportActivitySection a) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderDark),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${a.eventsAttended}/${a.eventsParticipated} events attended · '
              '${a.overall.present}/${a.overall.total} days present',
              style: const TextStyle(
                  color: AppTheme.textSecondary, fontSize: 12),
            ),
          ),
          Text('${a.overall.percentage}%',
              style: TextStyle(
                  color: pctColor(a.overall.percentage),
                  fontSize: 18,
                  fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _eventTile(ReportEvent e) {
    final color = pctColor(e.percentage);
    final dateStr =
        e.date != null ? DateFormat('dd MMM yyyy').format(e.date!.toLocal()) : '';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderDark),
      ),
      child: Row(
        children: [
          const Icon(Icons.event_rounded, color: AppTheme.primary, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.title,
                    style: const TextStyle(
                        color: AppTheme.textPrimary, fontSize: 13)),
                Text('$dateStr · ${e.present}/${e.durationDays} day(s)',
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 11)),
              ],
            ),
          ),
          Text('${e.percentage}%',
              style: TextStyle(
                  color: color, fontSize: 14, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  // ── Issues ──────────────────────────────────────────────────────────────────
  Widget _issuesSummary(ReportIssues i) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderDark),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _issueStat('Pending', i.pending, AppTheme.warning),
          _issueStat('Approved', i.approved, AppTheme.success),
          _issueStat('Rejected', i.rejected, AppTheme.error),
          _issueStat('Total', i.total, AppTheme.textSecondary),
        ],
      ),
    );
  }

  Widget _issueStat(String label, int value, Color color) {
    return Column(
      children: [
        Text('$value',
            style: TextStyle(
                color: color, fontSize: 18, fontWeight: FontWeight.w800)),
        Text(label,
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
      ],
    );
  }

  Widget _issueTile(ReportIssueItem i) {
    final dateStr = i.date != null
        ? DateFormat('dd MMM yyyy').format(i.date!.toLocal())
        : (i.day != null ? 'Day ${i.day}' : '');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(i.kind == 'class' ? 'CLASS' : 'ACTIVITY',
                    style: const TextStyle(
                        color: AppTheme.primary,
                        fontSize: 9,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${i.subject}${i.classType != null ? ' (${i.classType == 'practical' ? 'Lab' : 'Theory'})' : ''}',
                  style: const TextStyle(
                      color: AppTheme.textPrimary, fontSize: 13),
                ),
              ),
              StatusChip(status: i.status, fontSize: 10),
            ],
          ),
          const SizedBox(height: 4),
          Text(dateStr,
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
          if (i.reason.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('"${i.reason}"',
                style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                    fontStyle: FontStyle.italic)),
          ],
          if (i.facultyNote.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text('Note: ${i.facultyNote}',
                style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 11,
                    fontStyle: FontStyle.italic)),
          ],
        ],
      ),
    );
  }

  // ── Helpers ─────────────────────────────────────────────────────────────────
  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 2),
        child: Text(t,
            style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w700)),
      );

  Widget _emptyNote(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 2),
        child: Text(t,
            style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
      );
}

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
