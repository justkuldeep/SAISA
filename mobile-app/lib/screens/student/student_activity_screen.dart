import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../services/event_attendance_service.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';

class StudentActivityScreen extends StatefulWidget {
  const StudentActivityScreen({super.key});

  @override
  State<StudentActivityScreen> createState() => _StudentActivityScreenState();
}

class _StudentActivityScreenState extends State<StudentActivityScreen> {
  final _service = EventAttendanceService();
  List<Map<String, dynamic>> _activities = [];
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
      final data = await _service.getMyActivityAttendance();
      setState(() {
        _activities = data;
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
    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBarWithNotifications(title: 'Activity Attendance'),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: LoadingShimmer(itemCount: 4, itemHeight: 140),
            )
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline,
                          color: AppTheme.error, size: 48),
                      const SizedBox(height: 12),
                      Text(_error!,
                          style: const TextStyle(color: AppTheme.textSecondary),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      OutlinedButton(
                          onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                )
              : _activities.isEmpty
                  ? const Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.sports_esports_rounded,
                              color: AppTheme.textMuted, size: 64),
                          SizedBox(height: 16),
                          Text('No activity records',
                              style: TextStyle(color: AppTheme.textSecondary)),
                          SizedBox(height: 8),
                          Text('Register for events to see activity attendance',
                              style: TextStyle(
                                  color: AppTheme.textMuted, fontSize: 13),
                              textAlign: TextAlign.center),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      color: AppTheme.primary,
                      backgroundColor: AppTheme.cardDark,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _activities.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 14),
                        itemBuilder: (_, i) => _ActivityCard(
                          activity: _activities[i],
                          onVerificationSubmitted: _load,
                        ),
                      ),
                    ),
    );
  }
}

class _ActivityCard extends StatefulWidget {
  final Map<String, dynamic> activity;
  final VoidCallback onVerificationSubmitted;
  const _ActivityCard({
    required this.activity,
    required this.onVerificationSubmitted,
  });

  @override
  State<_ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<_ActivityCard> {
  bool _expanded = false;
  final _service = EventAttendanceService();
  bool _submitting = false;

  Map<String, dynamic> get _event => widget.activity['event'] ?? {};
  List<dynamic> get _dayDetails => widget.activity['dayDetails'] ?? [];
  Map<String, dynamic> get _summary => widget.activity['summary'] ?? {};
  bool get _hasPending => widget.activity['hasPendingRequest'] ?? false;

  Future<void> _submitVerification(int day) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Request Verification',
            style: TextStyle(color: AppTheme.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Day $day – ${_event['title']}',
                style: const TextStyle(color: AppTheme.textSecondary)),
            const SizedBox(height: 16),
            TextField(
              controller: reasonCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                hintText: 'Explain why you were absent...',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext, rootNavigator: true).pop(false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () =>
                  Navigator.of(dialogContext, rootNavigator: true).pop(true),
              child: const Text('Submit')),
        ],
      ),
    );

    if (confirmed != true) {
      reasonCtrl.dispose();
      return;
    }

    final reason = reasonCtrl.text.trim();
    reasonCtrl.dispose();

    setState(() => _submitting = true);
    try {
      await _service.submitVerificationRequest(
        eventId: _event['_id'],
        day: day,
        reason: reason,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Verification request submitted'),
            backgroundColor: AppTheme.success,
          ),
        );
        widget.onVerificationSubmitted();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(e.toString()), backgroundColor: AppTheme.error),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pct = (_summary['attendancePct'] as num?)?.toInt() ?? 0;
    final color = pct >= 75
        ? AppTheme.success
        : pct >= 60
            ? AppTheme.warning
            : AppTheme.error;
    final dateStr = _event['date'] != null
        ? DateFormat('dd MMM yyyy')
            .format(DateTime.tryParse(_event['date']) ?? DateTime.now())
        : '';

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderDark),
      ),
      child: Column(
        children: [
          // Header
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Center(
                      child: Text(
                        '$pct%',
                        style: TextStyle(
                            color: color,
                            fontSize: 14,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _event['title'] ?? 'Event',
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(Icons.calendar_today_outlined,
                                size: 12, color: AppTheme.textMuted),
                            const SizedBox(width: 4),
                            Text(dateStr,
                                style: const TextStyle(
                                    color: AppTheme.textMuted, fontSize: 12)),
                            const SizedBox(width: 12),
                            Text(
                              '${_summary['presentDays'] ?? 0}/${_summary['totalDays'] ?? 0} days',
                              style: const TextStyle(
                                  color: AppTheme.textMuted, fontSize: 12),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_hasPending)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.warning.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text('Pending',
                          style:
                              TextStyle(color: AppTheme.warning, fontSize: 11)),
                    ),
                  const SizedBox(width: 8),
                  Icon(
                    _expanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppTheme.textMuted,
                  ),
                ],
              ),
            ),
          ),

          // Expanded day details
          if (_expanded) ...[
            const Divider(height: 1, color: AppTheme.borderDark),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Day-wise Attendance',
                      style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500)),
                  const SizedBox(height: 12),
                  ..._dayDetails.map((d) {
                    final day = (d['day'] as num).toInt();
                    final status = d['status'] ?? 'not_marked';
                    final verifStatus = d['verificationStatus'];
                    final canRequest =
                        status == 'absent' || status == 'not_marked';
                    final alreadyRequested =
                        verifStatus == 'pending' || verifStatus == 'approved';

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.bgDark,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.borderDark),
                      ),
                      child: Row(
                        children: [
                          Text('Day $day',
                              style: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontWeight: FontWeight.w500)),
                          const Spacer(),
                          if (verifStatus != null) ...[
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child:
                                  StatusChip(status: verifStatus, fontSize: 11),
                            ),
                            if (d['verificationId'] != null)
                              GestureDetector(
                                onTap: () => context.push(
                                  '/issue-chat/${d['verificationId']}',
                                ),
                                child: Container(
                                  margin: const EdgeInsets.only(right: 8),
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: AppTheme.primary.withOpacity(0.15),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppTheme.primary.withOpacity(0.4),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    color: AppTheme.primary,
                                    size: 14,
                                  ),
                                ),
                              ),
                          ],
                          StatusChip(
                              status:
                                  status == 'not_marked' ? 'absent' : status,
                              fontSize: 11),
                          if (canRequest && !alreadyRequested) ...[
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: _submitting
                                  ? null
                                  : () => _submitVerification(day),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: AppTheme.primary.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: AppTheme.primary.withOpacity(0.4)),
                                ),
                                child: const Text('Verify',
                                    style: TextStyle(
                                        color: AppTheme.primary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
