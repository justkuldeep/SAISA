import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../services/event_service.dart';
import '../../services/event_attendance_service.dart';
import '../../models/event_model.dart';
import '../../models/event_attendance_model.dart';
import '../../widgets/loading_shimmer.dart';
import '../../widgets/status_chip.dart';
import '../../core/theme/app_theme.dart';
import 'package:intl/intl.dart';

class FacultyEventManageScreen extends StatefulWidget {
  final String eventId;
  const FacultyEventManageScreen({super.key, required this.eventId});

  @override
  State<FacultyEventManageScreen> createState() =>
      _FacultyEventManageScreenState();
}

class _FacultyEventManageScreenState extends State<FacultyEventManageScreen>
    with SingleTickerProviderStateMixin {
  final _eventService = EventService();
  final _attService = EventAttendanceService();
  late TabController _tabCtrl;

  EventModel? _event;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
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
      final event = await _eventService.getEventById(widget.eventId);
      setState(() {
        _event = event;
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
      appBar: AppBar(
        title: Text(_event?.title ?? 'Manage Event'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(20), child: LoadingShimmer(itemCount: 3))
          : _error != null
              ? Center(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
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
                    ]))
              : Column(
                  children: [
                    // Event info header
                    Container(
                      padding: const EdgeInsets.all(16),
                      color: AppTheme.surfaceDark,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_event!.title,
                                    style: const TextStyle(
                                        color: AppTheme.textPrimary,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700)),
                                const SizedBox(height: 4),
                                Text(
                                  '${DateFormat('dd MMM yyyy').format(_event!.date)} · ${_event!.venue} · ${_event!.durationDays}d',
                                  style: const TextStyle(
                                      color: AppTheme.textMuted, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          StatusChip(status: _event!.status),
                        ],
                      ),
                    ),
                    TabBar(
                      controller: _tabCtrl,
                      indicatorColor: AppTheme.primary,
                      labelColor: AppTheme.primary,
                      unselectedLabelColor: AppTheme.textMuted,
                      isScrollable: true,
                      tabs: const [
                        Tab(text: '🔔 Verifications'),
                        Tab(text: '✏️ Mark Attendance'),
                        Tab(text: '📊 View Attendance'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: _tabCtrl,
                        children: [
                          _VerificationTab(eventId: widget.eventId),
                          _ManualMarkTab(event: _event!),
                          _AttendanceViewTab(event: _event!),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}

// ── Tab 1: Verification Requests ──────────────────────────────────────────────

class _VerificationTab extends StatefulWidget {
  final String eventId;
  const _VerificationTab({required this.eventId});

  @override
  State<_VerificationTab> createState() => _VerificationTabState();
}

class _VerificationTabState extends State<_VerificationTab> {
  final _service = EventAttendanceService();
  List<VerificationRequestModel> _requests = [];
  bool _loading = true;
  String _statusFilter = 'pending';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final result = await _service.getVerificationRequests(
          status: _statusFilter, eventId: widget.eventId);
      setState(() {
        _requests = result['requests'];
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  Future<void> _approve(VerificationRequestModel req) async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Approve Request',
            style: TextStyle(color: AppTheme.textPrimary)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${req.studentName} – Day ${req.day}',
              style: const TextStyle(color: AppTheme.textSecondary)),
          const SizedBox(height: 12),
          TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Note (optional)')),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Approve')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _service.approveRequest(req.id, facultyNote: noteCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Approved'), backgroundColor: AppTheme.success));
        _load();
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString()), backgroundColor: AppTheme.error));
    }
  }

  Future<void> _reject(VerificationRequestModel req) async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: const Text('Reject Request',
            style: TextStyle(color: AppTheme.textPrimary)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${req.studentName} – Day ${req.day}',
              style: const TextStyle(color: AppTheme.textSecondary)),
          const SizedBox(height: 12),
          TextField(
              controller: noteCtrl,
              decoration:
                  const InputDecoration(labelText: 'Reason for rejection')),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Reject')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _service.rejectRequest(req.id, facultyNote: noteCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Rejected'), backgroundColor: AppTheme.warning));
        _load();
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString()), backgroundColor: AppTheme.error));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Filter chips
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: AppTheme.surfaceDark,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['pending', 'approved', 'rejected', 'all'].map((s) {
                final sel = _statusFilter == s;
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
                      color: sel ? AppTheme.primary : AppTheme.cardDark,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                          color: sel ? AppTheme.primary : AppTheme.borderDark),
                    ),
                    child: Text(s[0].toUpperCase() + s.substring(1),
                        style: TextStyle(
                            color: sel ? Colors.white : AppTheme.textSecondary,
                            fontSize: 12,
                            fontWeight: FontWeight.w500)),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: LoadingShimmer(itemCount: 4))
              : _requests.isEmpty
                  ? Center(
                      child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                          const Icon(Icons.verified_user_outlined,
                              color: AppTheme.textMuted, size: 56),
                          const SizedBox(height: 12),
                          Text('No $_statusFilter requests',
                              style: const TextStyle(
                                  color: AppTheme.textSecondary)),
                        ]))
                  : RefreshIndicator(
                      onRefresh: _load,
                      color: AppTheme.primary,
                      backgroundColor: AppTheme.cardDark,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _requests.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) {
                          final req = _requests[i];
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.cardDark,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.borderDark),
                            ),
                            child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Expanded(
                                        child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                          Text(req.studentName ?? 'Student',
                                              style: const TextStyle(
                                                  color: AppTheme.textPrimary,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w600)),
                                          if (req.studentEnrollment != null)
                                            Text(req.studentEnrollment!,
                                                style: const TextStyle(
                                                    color: AppTheme.textMuted,
                                                    fontSize: 12)),
                                        ])),
                                    StatusChip(status: req.status),
                                  ]),
                                  const SizedBox(height: 8),
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                        color: AppTheme.bgDark,
                                        borderRadius: BorderRadius.circular(8)),
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text('Day ${req.day}',
                                              style: const TextStyle(
                                                  color: AppTheme.primary,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600)),
                                          if (req.reason.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text('"${req.reason}"',
                                                style: const TextStyle(
                                                    color: AppTheme.textMuted,
                                                    fontSize: 12,
                                                    fontStyle:
                                                        FontStyle.italic)),
                                          ],
                                        ]),
                                  ),
                                  if (req.isPending) ...[
                                    const SizedBox(height: 10),
                                    Row(children: [
                                      Expanded(
                                          child: OutlinedButton(
                                        onPressed: () => _reject(req),
                                        style: OutlinedButton.styleFrom(
                                            foregroundColor: AppTheme.error,
                                            side: const BorderSide(
                                                color: AppTheme.error)),
                                        child: const Text('Reject'),
                                      )),
                                      const SizedBox(width: 10),
                                      Expanded(
                                          child: ElevatedButton(
                                        onPressed: () => _approve(req),
                                        child: const Text('Approve'),
                                      )),
                                    ]),
                                  ],
                                ]),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }
}

// ── Tab 2: Manual Mark ────────────────────────────────────────────────────────

class _ManualMarkTab extends StatefulWidget {
  final EventModel event;
  const _ManualMarkTab({required this.event});

  @override
  State<_ManualMarkTab> createState() => _ManualMarkTabState();
}

class _ManualMarkTabState extends State<_ManualMarkTab> {
  final _service = EventAttendanceService();
  int _day = 1;
  Map<String, String> _statusMap = {};
  List<Map<String, dynamic>> _participants = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadParticipants();
  }

  Future<void> _loadParticipants() async {
    setState(() => _loading = true);
    try {
      final data =
          await _service.getEventAttendance(widget.event.id, day: _day);
      final parts = List<Map<String, dynamic>>.from(data['participants'] ?? []);
      final init = <String, String>{};
      for (final p in parts) {
        final sid = p['student']['_id'].toString();
        init[sid] = p['days']?[_day.toString()] ?? 'present';
      }
      setState(() {
        _participants = parts;
        _statusMap = init;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  void _markAll(String status) {
    final all = <String, String>{};
    for (final p in _participants) {
      all[p['student']['_id'].toString()] = status;
    }
    setState(() => _statusMap = all);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final records = _participants.map((p) {
        final sid = p['student']['_id'].toString();
        return {'studentId': sid, 'status': _statusMap[sid] ?? 'present'};
      }).toList();
      await _service.markEventAttendanceManual(
          eventId: widget.event.id, day: _day, records: records);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Day $_day attendance saved'),
            backgroundColor: AppTheme.success));
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e.toString()), backgroundColor: AppTheme.error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Day selector + bulk buttons
        Container(
          padding: const EdgeInsets.all(12),
          color: AppTheme.surfaceDark,
          child: Column(
            children: [
              if (widget.event.durationDays > 1)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: List.generate(widget.event.durationDays, (i) {
                      final d = i + 1;
                      final sel = _day == d;
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _day = d;
                            _statusMap = {};
                          });
                          _loadParticipants();
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: sel
                                ? AppTheme.primary.withValues(alpha: 0.2)
                                : AppTheme.cardDark,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                                color: sel
                                    ? AppTheme.primary
                                    : AppTheme.borderDark),
                          ),
                          child: Text('Day $d',
                              style: TextStyle(
                                  color: sel
                                      ? AppTheme.primary
                                      : AppTheme.textMuted,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                        ),
                      );
                    }),
                  ),
                ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: OutlinedButton(
                        onPressed: () => _markAll('present'),
                        child: const Text('All Present'))),
                const SizedBox(width: 10),
                Expanded(
                    child: OutlinedButton(
                        onPressed: () => _markAll('absent'),
                        style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.error,
                            side: const BorderSide(color: AppTheme.error)),
                        child: const Text('All Absent'))),
              ]),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: LoadingShimmer(itemCount: 6, itemHeight: 60))
              : _participants.isEmpty
                  ? const Center(
                      child: Text('No participants enrolled',
                          style: TextStyle(color: AppTheme.textSecondary)))
                  : ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: _participants.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final p = _participants[i];
                        final sid = p['student']['_id'].toString();
                        final status = _statusMap[sid] ?? 'present';
                        final isPresent = status == 'present';
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: isPresent
                                ? AppTheme.success.withValues(alpha: 0.08)
                                : AppTheme.error.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: isPresent
                                    ? AppTheme.success.withValues(alpha: 0.3)
                                    : AppTheme.error.withValues(alpha: 0.3)),
                          ),
                          child: Row(children: [
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(p['student']['name'] ?? '',
                                      style: const TextStyle(
                                          color: AppTheme.textPrimary,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600)),
                                  Text(p['student']['enrollmentNumber'] ?? '',
                                      style: const TextStyle(
                                          color: AppTheme.textMuted,
                                          fontSize: 12)),
                                ])),
                            GestureDetector(
                              onTap: () => setState(() => _statusMap[sid] =
                                  isPresent ? 'absent' : 'present'),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isPresent
                                      ? AppTheme.success.withValues(alpha: 0.2)
                                      : AppTheme.error.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  isPresent ? 'Present' : 'Absent',
                                  style: TextStyle(
                                      color: isPresent
                                          ? AppTheme.success
                                          : AppTheme.error,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ]),
                        );
                      },
                    ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving || _participants.isEmpty ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : Text(
                      'Save Day $_day Attendance (${_participants.length} students)'),
            ),
          ),
        ),
      ],
    );
  }
}

// ── Tab 3: Attendance View ────────────────────────────────────────────────────

class _AttendanceViewTab extends StatefulWidget {
  final EventModel event;
  const _AttendanceViewTab({required this.event});

  @override
  State<_AttendanceViewTab> createState() => _AttendanceViewTabState();
}

class _AttendanceViewTabState extends State<_AttendanceViewTab> {
  final _service = EventAttendanceService();
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final data = await _service.getEventAttendance(widget.event.id);
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading)
      return const Padding(
          padding: EdgeInsets.all(20), child: LoadingShimmer(itemCount: 5));
    final participants =
        List<Map<String, dynamic>>.from(_data?['participants'] ?? []);
    final days = (widget.event.durationDays);

    if (participants.isEmpty) {
      return const Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.people_outline, color: AppTheme.textMuted, size: 56),
        SizedBox(height: 12),
        Text('No attendance records yet',
            style: TextStyle(color: AppTheme.textSecondary)),
      ]));
    }

    return RefreshIndicator(
      onRefresh: _load,
      color: AppTheme.primary,
      backgroundColor: AppTheme.cardDark,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: participants.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final p = participants[i];
          final student = p['student'] as Map<String, dynamic>;
          final dayMap = p['days'] as Map<String, dynamic>? ?? {};
          final pct = (p['attendancePct'] as num?)?.toInt() ?? 0;
          final color = pct >= 75
              ? AppTheme.success
              : pct >= 50
                  ? AppTheme.warning
                  : AppTheme.error;

          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.cardDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.borderDark),
            ),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(student['name'] ?? '',
                          style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600)),
                      Text(student['enrollmentNumber'] ?? '',
                          style: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 12)),
                    ])),
                Text('$pct%',
                    style: TextStyle(
                        color: color,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
              ]),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(days, (d) {
                  final status = dayMap[(d + 1).toString()];
                  final c = status == 'present'
                      ? AppTheme.success
                      : status == 'absent'
                          ? AppTheme.error
                          : AppTheme.textMuted;
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: c.withValues(alpha: 0.3)),
                    ),
                    child: Text('D${d + 1}: ${status ?? '—'}',
                        style: TextStyle(
                            color: c,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                  );
                }),
              ),
            ]),
          );
        },
      ),
    );
  }
}
