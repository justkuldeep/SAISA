import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../core/network/api_exception.dart';
import '../../models/correction_model.dart';
import '../../services/correction_service.dart';
import '../../widgets/status_chip.dart';

/// Faculty / coordinator inbox for attendance-correction requests assigned to
/// them. Approve appends an attendance row + bumps the student's summary on the
/// backend; reject records a note. Feature 1 / Solution Approach 1 + 4.
class CorrectionInboxScreen extends StatefulWidget {
  const CorrectionInboxScreen({super.key});

  @override
  State<CorrectionInboxScreen> createState() => _CorrectionInboxScreenState();
}

class _CorrectionInboxScreenState extends State<CorrectionInboxScreen> {
  final _service = CorrectionService();

  static const _statuses = ['pending', 'approved', 'rejected'];
  String _status = 'pending';

  List<CorrectionRequest> _items = [];
  bool _loading = true;
  String? _error;
  String? _busyId; // request currently being approved/rejected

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
      final items = await _service.getInbox(status: _status);
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _review(CorrectionRequest item, bool approve) async {
    final note = await _askNote(approve);
    if (note == null) return; // cancelled

    setState(() => _busyId = item.id);
    try {
      if (approve) {
        await _service.approve(item.id, facultyNote: note);
      } else {
        await _service.reject(item.id, facultyNote: note);
      }
      if (!mounted) return;
      _snack(
        approve ? 'Approved — student % updated.' : 'Request rejected.',
        approve ? AppTheme.success : AppTheme.warning,
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      _snack(e.message, AppTheme.error);
    } catch (e) {
      if (!mounted) return;
      _snack('Action failed: $e', AppTheme.error);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<String?> _askNote(bool approve) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.cardDark,
        title: Text(approve ? 'Approve request' : 'Reject request',
            style: const TextStyle(color: AppTheme.textPrimary)),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          maxLength: 300,
          decoration: InputDecoration(
            hintText: approve
                ? 'Optional note for the student'
                : 'Reason for rejection (optional)',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: approve ? AppTheme.success : AppTheme.error),
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(approve ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );
  }

  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: color),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(title: const Text('Correction Inbox')),
      body: Column(
        children: [
          // Status filter
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: _statuses.map((s) {
                final selected = s == _status;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(s[0].toUpperCase() + s.substring(1)),
                    selected: selected,
                    onSelected: (_) {
                      if (s != _status) {
                        setState(() => _status = s);
                        _load();
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              color: AppTheme.primary,
              backgroundColor: AppTheme.cardDark,
              child: _body(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return ListView(
        children: [
          const SizedBox(height: 120),
          const Icon(Icons.error_outline, color: AppTheme.error, size: 48),
          const SizedBox(height: 12),
          Text(_error!,
              style: const TextStyle(color: AppTheme.textSecondary),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Center(
              child: OutlinedButton(
                  onPressed: _load, child: const Text('Retry'))),
        ],
      );
    }
    if (_items.isEmpty) {
      return ListView(
        children: [
          const SizedBox(height: 150),
          const Icon(Icons.inbox_outlined,
              color: AppTheme.textMuted, size: 64),
          const SizedBox(height: 16),
          Center(
            child: Text('No $_status requests',
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 16)),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: _items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _InboxCard(
        item: _items[i],
        busy: _busyId == _items[i].id,
        onApprove: () => _review(_items[i], true),
        onReject: () => _review(_items[i], false),
      ),
    );
  }
}

class _InboxCard extends StatelessWidget {
  final CorrectionRequest item;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const _InboxCard({
    required this.item,
    required this.busy,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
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
          // Student + status
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  (item.studentName ?? '?').characters.first.toUpperCase(),
                  style: const TextStyle(
                      color: AppTheme.primary, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.studentName ?? 'Student',
                        style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600)),
                    if ((item.studentEnrollment ?? '').isNotEmpty)
                      Text(item.studentEnrollment!,
                          style: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              StatusChip(status: item.status),
            ],
          ),
          const SizedBox(height: 12),

          // Slot
          Row(
            children: [
              Icon(
                item.isDaily
                    ? Icons.menu_book_rounded
                    : Icons.sports_esports_rounded,
                size: 16,
                color: AppTheme.secondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(item.slotLabel,
                    style: const TextStyle(
                        color: AppTheme.textPrimary, fontSize: 14)),
              ),
              if (item.isDaily && item.attendanceDate != null)
                Text(DateFormat('dd MMM yyyy').format(item.attendanceDate!),
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 12)),
            ],
          ),

          if (item.reason.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(item.reason,
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 13)),
          ],

          // Actions (pending only)
          if (item.isPending) ...[
            const SizedBox(height: 14),
            if (busy)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(6),
                  child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.error,
                        side: const BorderSide(color: AppTheme.error),
                      ),
                      onPressed: onReject,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      label: const Text('Reject'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.success),
                      onPressed: onApprove,
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Approve'),
                    ),
                  ),
                ],
              ),
          ] else if ((item.facultyNote ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Note: ${item.facultyNote}',
                style: const TextStyle(
                    color: AppTheme.textMuted, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}
