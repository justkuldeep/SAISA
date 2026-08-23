import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../providers/auth_provider.dart';
import '../../providers/notification_provider.dart';
import '../../services/event_attendance_service.dart';
import '../../services/insights_service.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';
import 'package:intl/intl.dart';

class CoordinatorDashboardScreen extends StatefulWidget {
  const CoordinatorDashboardScreen({super.key});

  @override
  State<CoordinatorDashboardScreen> createState() =>
      _CoordinatorDashboardScreenState();
}

class _CoordinatorDashboardScreenState
    extends State<CoordinatorDashboardScreen> {
  final _service = EventAttendanceService();
  final _insightsService = InsightsService();

  List<Map<String, dynamic>> _overview = [];
  AnomalyResult? _anomalyResult;
  RiskSummary? _riskSummary;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<NotificationProvider>().fetchNotifications();
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      // Load overview + anomalies + risk summary in parallel
      final results = await Future.wait([
        _service.getCoordinatorOverview(),
        _insightsService.getAnomalies().catchError((_) =>
            AnomalyResult(anomalies: [], cohortAvgPct: 0, totalAnalyzed: 0)),
        _insightsService.getRiskReport().catchError((_) => RiskReport(
            students: [],
            summary: RiskSummary(
                total: 0, critical: 0, warning: 0, caution: 0, safe: 0))),
      ]);
      setState(() {
        _overview = List<Map<String, dynamic>>.from(
            (results[0] as Map)['overview'] ?? []);
        _anomalyResult = results[1] as AnomalyResult;
        _riskSummary = (results[2] as RiskReport).summary;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;

    // Aggregate stats
    final totalEvents = _overview.length;
    final totalParticipants = _overview.fold<int>(
        0,
        (s, e) =>
            s + ((e['stats']?['totalParticipants'] as num?)?.toInt() ?? 0));
    final pendingVerifs = _overview.fold<int>(
        0,
        (s, e) =>
            s + ((e['stats']?['pendingVerifications'] as num?)?.toInt() ?? 0));

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBarWithNotifications(title: 'Coordinator Overview'),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppTheme.primary,
        backgroundColor: AppTheme.cardDark,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Banner
              _CoordBanner(name: user?.name ?? 'Coordinator'),
              const SizedBox(height: 24),

              if (!_loading && _error == null) ...[
                // Summary stats
                Row(
                  children: [
                    Expanded(
                      child: _SummaryCard(
                        label: 'Total Events',
                        value: '$totalEvents',
                        icon: Icons.event_rounded,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SummaryCard(
                        label: 'Participants',
                        value: '$totalParticipants',
                        icon: Icons.people_rounded,
                        color: AppTheme.secondary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SummaryCard(
                        label: 'Pending',
                        value: '$pendingVerifs',
                        icon: Icons.pending_actions_rounded,
                        color: AppTheme.warning,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // ── AI Insights row ──────────────────────────────────────
                _InsightsRow(
                  riskSummary: _riskSummary,
                  anomalyCount: _anomalyResult?.anomalies.length ?? 0,
                ),
                const SizedBox(height: 16),

                // ── Quick actions: correction inbox + CSV report ─────────
                Row(
                  children: [
                    Expanded(
                      child: _ActionTile(
                        label: 'Correction Inbox',
                        icon: Icons.inbox_rounded,
                        color: AppTheme.primary,
                        onTap: () => context.push('/corrections/inbox'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ActionTile(
                        label: 'CSV Report',
                        icon: Icons.download_rounded,
                        color: AppTheme.secondary,
                        onTap: () => context.push('/coordinator/reports'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // ── Anomaly alerts ───────────────────────────────────────
                if (_anomalyResult != null &&
                    _anomalyResult!.anomalies.isNotEmpty) ...[
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome_rounded,
                          color: AppTheme.warning, size: 18),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Anomaly Alerts',
                          style: TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${_anomalyResult!.anomalies.length} detected',
                        style: const TextStyle(
                            color: AppTheme.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ..._anomalyResult!.anomalies.take(3).map(
                        (a) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _AnomalyCard(anomaly: a),
                        ),
                      ),
                  if (_anomalyResult!.anomalies.length > 3)
                    Center(
                      child: TextButton(
                        onPressed: () => context.go('/coordinator'),
                        child: Text(
                            'View all ${_anomalyResult!.anomalies.length} anomalies'),
                      ),
                    ),
                  const SizedBox(height: 12),
                ],

                // Chart
                if (_overview.isNotEmpty) ...[
                  const Text(
                    'Event Attendance Overview',
                    style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  _AttendanceChart(overview: _overview),
                  const SizedBox(height: 24),
                ],
              ],

              const Text(
                'All Events',
                style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),

              if (_loading)
                const LoadingShimmer(itemCount: 4, itemHeight: 110)
              else if (_error != null)
                Center(
                  child: Column(
                    children: [
                      const Icon(Icons.error_outline,
                          color: AppTheme.error, size: 48),
                      const SizedBox(height: 12),
                      Text(_error!,
                          style:
                              const TextStyle(color: AppTheme.textSecondary)),
                      const SizedBox(height: 16),
                      OutlinedButton(
                          onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                )
              else if (_overview.isEmpty)
                const Center(
                  child: Column(
                    children: [
                      Icon(Icons.event_busy_rounded,
                          color: AppTheme.textMuted, size: 64),
                      SizedBox(height: 16),
                      Text('No events yet',
                          style: TextStyle(color: AppTheme.textSecondary)),
                    ],
                  ),
                )
              else
                ..._overview.map((item) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _EventOverviewCard(
                        item: item,
                        onTap: () => context
                            .go('/coordinator/events/${item['event']['_id']}'),
                      ),
                    )),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoordBanner extends StatelessWidget {
  final String name;
  const _CoordBanner({required this.name});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0D1B2A), AppTheme.primaryDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Coordinator Panel',
                    style: TextStyle(color: Colors.white60, fontSize: 13)),
                const SizedBox(height: 4),
                Text(name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.admin_panel_settings_rounded,
                color: Colors.white, size: 28),
          ),
        ],
      ),
    );
  }
}

// ── AI Insights shortcut row ──────────────────────────────────────────────────

class _InsightsRow extends StatelessWidget {
  final RiskSummary? riskSummary;
  final int anomalyCount;
  const _InsightsRow({required this.riskSummary, required this.anomalyCount});

  @override
  Widget build(BuildContext context) {
    final atRisk = (riskSummary?.critical ?? 0) +
        (riskSummary?.warning ?? 0) +
        (riskSummary?.caution ?? 0);

    return Row(
      children: [
        // Risk report shortcut
        Expanded(
          child: GestureDetector(
            onTap: () => context.go('/coordinator/risk'),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border:
                    Border.all(color: AppTheme.error.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: AppTheme.error.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.trending_down_rounded,
                        color: AppTheme.error, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$atRisk',
                          style: const TextStyle(
                              color: AppTheme.error,
                              fontSize: 20,
                              fontWeight: FontWeight.w800),
                        ),
                        const Text('At-Risk Students',
                            style: TextStyle(
                                color: AppTheme.textMuted, fontSize: 11)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textMuted, size: 16),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        // Anomalies shortcut
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.warning.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border:
                  Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.auto_awesome_rounded,
                      color: AppTheme.warning, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$anomalyCount',
                        style: const TextStyle(
                            color: AppTheme.warning,
                            fontSize: 20,
                            fontWeight: FontWeight.w800),
                      ),
                      const Text('Anomalies',
                          style: TextStyle(
                              color: AppTheme.textMuted, fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Anomaly card ──────────────────────────────────────────────────────────────

class _AnomalyCard extends StatelessWidget {
  final EventAnomaly anomaly;
  const _AnomalyCard({required this.anomaly});

  @override
  Widget build(BuildContext context) {
    final isHigh = anomaly.severity == 'high';
    final color = isHigh ? AppTheme.error : AppTheme.warning;
    final dateStr = anomaly.eventDate != null
        ? DateFormat('dd MMM yyyy').format(anomaly.eventDate!)
        : '';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title row
          Row(
            children: [
              Icon(
                isHigh
                    ? Icons.error_outline_rounded
                    : Icons.warning_amber_rounded,
                color: color,
                size: 16,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  anomaly.eventTitle,
                  style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w600),
                ),
              ),
              // Severity badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isHigh ? 'High' : 'Medium',
                  style: TextStyle(
                      color: color, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Attendance comparison
          Row(
            children: [
              // Event attendance %
              _StatPill(
                label: 'Event',
                value: '${anomaly.attendancePct}%',
                color: color,
              ),
              const SizedBox(width: 8),
              // Cohort average
              if (anomaly.cohortAvgPct > 0)
                _StatPill(
                  label: 'Avg',
                  value: '${anomaly.cohortAvgPct}%',
                  color: AppTheme.textMuted,
                ),
              const Spacer(),
              if (dateStr.isNotEmpty)
                Text(dateStr,
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 8),

          // First reason
          Text(
            anomaly.reasons.first,
            style: TextStyle(color: color, fontSize: 12),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),

          // Pending verifications flag
          if (anomaly.pendingVerifications > 0) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.pending_actions_rounded,
                    size: 12, color: AppTheme.warning),
                const SizedBox(width: 4),
                Text(
                  '${anomaly.pendingVerifications} pending verification${anomaly.pendingVerifications > 1 ? 's' : ''}',
                  style: const TextStyle(color: AppTheme.warning, fontSize: 11),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _StatPill(
      {required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $value',
        style:
            TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _ActionTile({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                    color: color, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                color: AppTheme.textMuted, size: 18),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _SummaryCard(
      {required this.label,
      required this.value,
      required this.icon,
      required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 8),
          Text(value,
              style: TextStyle(
                  color: color, fontSize: 22, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(label,
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _AttendanceChart extends StatelessWidget {
  final List<Map<String, dynamic>> overview;
  const _AttendanceChart({required this.overview});

  @override
  Widget build(BuildContext context) {
    final items = overview.take(6).toList();

    return Container(
      height: 200,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderDark),
      ),
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceAround,
          maxY: 100,
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final title = items[groupIndex]['event']?['title'] ?? '';
                return BarTooltipItem(
                  '${title.length > 10 ? title.substring(0, 10) + '…' : title}\n${rod.toY.toInt()}%',
                  const TextStyle(color: Colors.white, fontSize: 12),
                );
              },
            ),
          ),
          titlesData: FlTitlesData(
            show: true,
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  final idx = value.toInt();
                  if (idx >= items.length) return const SizedBox.shrink();
                  final title = items[idx]['event']?['title']?.toString() ?? '';
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      title.length > 6 ? title.substring(0, 6) : title,
                      style: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 10),
                    ),
                  );
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 25,
                getTitlesWidget: (value, meta) => Text(
                  '${value.toInt()}%',
                  style:
                      const TextStyle(color: AppTheme.textMuted, fontSize: 10),
                ),
              ),
            ),
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: 25,
            getDrawingHorizontalLine: (_) => const FlLine(
              color: AppTheme.borderDark,
              strokeWidth: 1,
            ),
          ),
          borderData: FlBorderData(show: false),
          barGroups: items.asMap().entries.map((e) {
            final pct =
                (e.value['stats']?['attendancePct'] as num?)?.toDouble() ?? 0;
            final color = pct >= 75
                ? AppTheme.success
                : pct >= 50
                    ? AppTheme.warning
                    : AppTheme.error;
            return BarChartGroupData(
              x: e.key,
              barRods: [
                BarChartRodData(
                  toY: pct,
                  color: color,
                  width: 20,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _EventOverviewCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onTap;
  const _EventOverviewCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final event = item['event'] ?? {};
    final stats = item['stats'] ?? {};
    final pct = (stats['attendancePct'] as num?)?.toInt() ?? 0;
    final pending = (stats['pendingVerifications'] as num?)?.toInt() ?? 0;
    final color = pct >= 75
        ? AppTheme.success
        : pct >= 50
            ? AppTheme.warning
            : AppTheme.error;
    final dateStr = event['date'] != null
        ? DateFormat('dd MMM yyyy')
            .format(DateTime.tryParse(event['date']) ?? DateTime.now())
        : '';

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.borderDark),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    event['title'] ?? 'Event',
                    style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600),
                  ),
                ),
                StatusChip(status: event['status'] ?? 'upcoming'),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.calendar_today_outlined,
                    size: 13, color: AppTheme.textMuted),
                const SizedBox(width: 5),
                Text(dateStr,
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 12)),
                const Spacer(),
                if (pending > 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.warning.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$pending pending',
                      style: const TextStyle(
                          color: AppTheme.warning, fontSize: 11),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: pct / 100,
                      backgroundColor: color.withValues(alpha: 0.15),
                      valueColor: AlwaysStoppedAnimation(color),
                      minHeight: 6,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '$pct%',
                  style: TextStyle(
                      color: color, fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${stats['totalParticipants'] ?? 0} participants · ${stats['presentRecords'] ?? 0} present',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
