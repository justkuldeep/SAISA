import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../services/event_attendance_service.dart';
import '../../services/attendance_service.dart';
import '../../models/event_attendance_model.dart';
import '../../models/attendance_model.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';

class FacultyVerificationScreen extends StatefulWidget {
  const FacultyVerificationScreen({super.key});

  @override
  State<FacultyVerificationScreen> createState() =>
      _FacultyVerificationScreenState();
}

class _FacultyVerificationScreenState extends State<FacultyVerificationScreen> {
  final _service = EventAttendanceService();
  final _attendanceService = AttendanceService();
  List<VerificationRequestModel> _requests = [];
  List<ClassVerificationRequestModel> _classRequests = [];
  bool _loading = true;
  String? _error;
  String _statusFilter = 'pending';

  /// 'activity' = event verification requests, 'class' = daily-class requests.
  String _type = 'activity';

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
      if (_type == 'class') {
        final result = await _attendanceService.getClassVerificationRequests(
            status: _statusFilter);
        setState(() {
          _classRequests = result;
          _loading = false;
        });
      } else {
        final result =
            await _service.getVerificationRequests(status: _statusFilter);
        setState(() {
          _requests = result['requests'];
          _loading = false;
        });
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _approveClass(ClassVerificationRequestModel req) async {
    final noteCtrl = TextEditingController();
    final confirmed = await _classReviewDialog(
      req: req,
      title: 'Approve Request',
      actionLabel: 'Approve',
      noteCtrl: noteCtrl,
      noteLabel: 'Faculty Note (optional)',
      showReason: true,
    );
    if (confirmed != true) return;

    try {
      await _attendanceService.approveClassRequest(req.id,
          facultyNote: noteCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Request approved'),
              backgroundColor: AppTheme.success),
        );
        _load();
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

  Future<void> _rejectClass(ClassVerificationRequestModel req) async {
    final noteCtrl = TextEditingController();
    final confirmed = await _classReviewDialog(
      req: req,
      title: 'Reject Request',
      actionLabel: 'Reject',
      noteCtrl: noteCtrl,
      noteLabel: 'Reason for rejection *',
      showReason: false,
      destructive: true,
    );
    if (confirmed != true) return;

    try {
      await _attendanceService.rejectClassRequest(req.id,
          facultyNote: noteCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Request rejected'),
              backgroundColor: AppTheme.warning),
        );
        _load();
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

  Future<bool?> _classReviewDialog({
    required ClassVerificationRequestModel req,
    required String title,
    required String actionLabel,
    required TextEditingController noteCtrl,
    required String noteLabel,
    required bool showReason,
    bool destructive = false,
  }) {
    final dateStr = req.attendanceDate != null
        ? DateFormat('dd MMM yyyy').format(req.attendanceDate!.toLocal())
        : '';
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text(title, style: const TextStyle(color: AppTheme.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${req.studentName ?? 'Student'} – ${req.subject} '
              '(${req.classType == 'practical' ? 'Lab' : 'Theory'}) · $dateStr',
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
            if (showReason && req.reason.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.bgDark,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('"${req.reason}"',
                    style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontStyle: FontStyle.italic,
                        fontSize: 13)),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              decoration: InputDecoration(labelText: noteLabel),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          ElevatedButton(
              style: destructive
                  ? ElevatedButton.styleFrom(backgroundColor: AppTheme.error)
                  : null,
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(actionLabel)),
        ],
      ),
    );
  }

  Future<void> _approve(VerificationRequestModel req) async {
    final noteCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Approve Request',
            style: TextStyle(color: AppTheme.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${req.studentName} – ${req.eventTitle} Day ${req.day}',
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            if (req.reason.isNotEmpty)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.bgDark,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('"${req.reason}"',
                    style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontStyle: FontStyle.italic,
                        fontSize: 13)),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Faculty Note (optional)',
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
              child: const Text('Approve')),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _service.approveRequest(req.id, facultyNote: noteCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Request approved'),
              backgroundColor: AppTheme.success),
        );
        _load();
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

  Future<void> _reject(VerificationRequestModel req) async {
    final noteCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Reject Request',
            style: TextStyle(color: AppTheme.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${req.studentName} – ${req.eventTitle} Day ${req.day}',
              style: const TextStyle(color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Reason for rejection *',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Reject')),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _service.rejectRequest(req.id, facultyNote: noteCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Request rejected'),
              backgroundColor: AppTheme.warning),
        );
        _load();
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
    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBarWithNotifications(title: 'Verification Requests'),
      body: Column(
        children: [
          // Type toggle — Activity (events) vs Class (daily lectures)
          Container(
            color: AppTheme.surfaceDark,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: [
                _typeTab('activity', 'Activity', Icons.event_rounded),
                const SizedBox(width: 8),
                _typeTab('class', 'Class', Icons.menu_book_rounded),
              ],
            ),
          ),
          // Filter tabs
          Container(
            color: AppTheme.surfaceDark,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: ['pending', 'approved', 'rejected', 'all'].map((s) {
                final isSelected = _statusFilter == s;
                return GestureDetector(
                  onTap: () {
                    setState(() => _statusFilter = s);
                    _load();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.only(right: 8),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.primary : AppTheme.cardDark,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color:
                            isSelected ? AppTheme.primary : AppTheme.borderDark,
                      ),
                    ),
                    child: Text(
                      s[0].toUpperCase() + s.substring(1),
                      style: TextStyle(
                        color:
                            isSelected ? Colors.white : AppTheme.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          Expanded(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: LoadingShimmer(itemCount: 5, itemHeight: 110),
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
                                style: const TextStyle(
                                    color: AppTheme.textSecondary)),
                            const SizedBox(height: 16),
                            OutlinedButton(
                                onPressed: _load, child: const Text('Retry')),
                          ],
                        ),
                      )
                    : _buildList(),
          ),
        ],
      ),
    );
  }

  Widget _typeTab(String value, String label, IconData icon) {
    final isSelected = _type == value;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_type == value) return;
          setState(() => _type = value);
          _load();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: isSelected
                ? AppTheme.primary.withValues(alpha: 0.15)
                : AppTheme.cardDark,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppTheme.primary : AppTheme.borderDark,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 16,
                  color: isSelected ? AppTheme.primary : AppTheme.textMuted),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? AppTheme.primary : AppTheme.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.verified_user_outlined,
              color: AppTheme.textMuted, size: 64),
          const SizedBox(height: 16),
          Text(
            'No $_statusFilter ${_type == 'class' ? 'class' : 'activity'} requests',
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_type == 'class') {
      if (_classRequests.isEmpty) return _emptyState();
      return RefreshIndicator(
        onRefresh: _load,
        color: AppTheme.primary,
        backgroundColor: AppTheme.cardDark,
        child: ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: _classRequests.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) => _ClassRequestCard(
            request: _classRequests[i],
            onApprove: () => _approveClass(_classRequests[i]),
            onReject: () => _rejectClass(_classRequests[i]),
          ),
        ),
      );
    }

    if (_requests.isEmpty) return _emptyState();
    return RefreshIndicator(
      onRefresh: _load,
      color: AppTheme.primary,
      backgroundColor: AppTheme.cardDark,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _requests.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) => _RequestCard(
          request: _requests[i],
          onApprove: () => _approve(_requests[i]),
          onReject: () => _reject(_requests[i]),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  final VerificationRequestModel request;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  const _RequestCard(
      {required this.request, required this.onApprove, required this.onReject});

  @override
  Widget build(BuildContext context) {
    final dateStr = request.createdAt != null
        ? DateFormat('dd MMM, hh:mm a').format(request.createdAt!)
        : '';

    return Container(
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.studentName ?? 'Student',
                      style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600),
                    ),
                    if (request.studentEnrollment != null)
                      Text(request.studentEnrollment!,
                          style: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chat_bubble_outline_rounded,
                    color: AppTheme.primary, size: 20),
                onPressed: () => context.push('/issue-chat/${request.id}'),
                tooltip: 'Chat with student',
              ),
              const SizedBox(width: 4),
              StatusChip(status: request.status),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.bgDark,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.event_outlined,
                        size: 14, color: AppTheme.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${request.eventTitle ?? 'Event'} – Day ${request.day}',
                        style: const TextStyle(
                            color: AppTheme.textSecondary, fontSize: 13),
                      ),
                    ),
                  ],
                ),
                if (request.reason.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '"${request.reason}"',
                    style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                        fontStyle: FontStyle.italic),
                  ),
                ],
                const SizedBox(height: 4),
                Text(dateStr,
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 11)),
              ],
            ),
          ),
          if (request.isPending) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onReject,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.error,
                      side: const BorderSide(color: AppTheme.error),
                    ),
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: onApprove,
                    child: const Text('Approve'),
                  ),
                ),
              ],
            ),
          ],
          if (request.facultyNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Note: ${request.facultyNote}',
              style: const TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 12,
                  fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Daily-class attendance request card ───────────────────────────────────────

class _ClassRequestCard extends StatelessWidget {
  final ClassVerificationRequestModel request;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  const _ClassRequestCard(
      {required this.request, required this.onApprove, required this.onReject});

  @override
  Widget build(BuildContext context) {
    final createdStr = request.createdAt != null
        ? DateFormat('dd MMM, hh:mm a').format(request.createdAt!.toLocal())
        : '';
    final classDateStr = request.attendanceDate != null
        ? DateFormat('EEE, dd MMM yyyy')
            .format(request.attendanceDate!.toLocal())
        : '';
    final isLab = request.classType == 'practical';

    return Container(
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.studentName ?? 'Student',
                      style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w600),
                    ),
                    if (request.studentEnrollment != null)
                      Text(request.studentEnrollment!,
                          style: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              StatusChip(status: request.status),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppTheme.bgDark,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      isLab
                          ? Icons.science_outlined
                          : Icons.menu_book_outlined,
                      size: 14,
                      color: AppTheme.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${request.subject} · ${isLab ? 'Lab' : 'Theory'}'
                        '${classDateStr.isNotEmpty ? ' · $classDateStr' : ''}',
                        style: const TextStyle(
                            color: AppTheme.textSecondary, fontSize: 13),
                      ),
                    ),
                  ],
                ),
                if (request.reason.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '"${request.reason}"',
                    style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                        fontStyle: FontStyle.italic),
                  ),
                ],
                if (createdStr.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(createdStr,
                      style: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 11)),
                ],
              ],
            ),
          ),
          if (request.isPending) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onReject,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.error,
                      side: const BorderSide(color: AppTheme.error),
                    ),
                    child: const Text('Reject'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: onApprove,
                    child: const Text('Approve'),
                  ),
                ),
              ],
            ),
          ],
          if (request.facultyNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Note: ${request.facultyNote}',
              style: const TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 12,
                  fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }
}
