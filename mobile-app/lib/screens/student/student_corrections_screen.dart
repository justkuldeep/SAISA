import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../models/correction_model.dart';
import '../../services/correction_service.dart';
import '../../widgets/status_chip.dart';
import 'raise_correction_screen.dart';

/// Student view of their attendance queries (CorrectionRequests) — submit new
/// ones and track status + the coordinator's note. Solution Approach 1.
class StudentCorrectionsScreen extends StatefulWidget {
  const StudentCorrectionsScreen({super.key});

  @override
  State<StudentCorrectionsScreen> createState() =>
      _StudentCorrectionsScreenState();
}

class _StudentCorrectionsScreenState extends State<StudentCorrectionsScreen> {
  final _service = CorrectionService();
  List<CorrectionRequest> _items = [];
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
      final items = await _service.getMyCorrections();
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

  Future<void> _raise() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const RaiseCorrectionScreen()),
    );
    if (created == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(title: const Text('Attendance Queries')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _raise,
        backgroundColor: AppTheme.primary,
        icon: const Icon(Icons.add, color: Colors.white),
        label: const Text('Raise query', style: TextStyle(color: Colors.white)),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppTheme.primary,
        backgroundColor: AppTheme.cardDark,
        child: _body(),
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
        children: const [
          SizedBox(height: 140),
          Icon(Icons.fact_check_outlined,
              color: AppTheme.textMuted, size: 64),
          SizedBox(height: 16),
          Center(
            child: Text('No queries yet',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 16)),
          ),
          SizedBox(height: 6),
          Center(
            child: Text('Tap "Raise query" to dispute an attendance record.',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
          ),
        ],
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(20),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: _items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _CorrectionCard(item: _items[i]),
    );
  }
}

class _CorrectionCard extends StatelessWidget {
  final CorrectionRequest item;
  const _CorrectionCard({required this.item});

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
          Row(
            children: [
              Icon(
                item.isDaily
                    ? Icons.menu_book_rounded
                    : Icons.sports_esports_rounded,
                size: 18,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(item.slotLabel,
                    style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
              ),
              StatusChip(status: item.status),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.schedule_rounded,
                  size: 13, color: AppTheme.textMuted),
              const SizedBox(width: 5),
              Text(
                'Raised ${DateFormat('dd MMM yyyy').format(item.createdAt)}',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
              ),
              if (item.isDaily && item.attendanceDate != null) ...[
                const SizedBox(width: 12),
                const Icon(Icons.event_outlined,
                    size: 13, color: AppTheme.textMuted),
                const SizedBox(width: 5),
                Text(
                  DateFormat('dd MMM').format(item.attendanceDate!),
                  style:
                      const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                ),
              ],
            ],
          ),
          if (item.reason.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(item.reason,
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 13)),
          ],
          if ((item.facultyNote ?? '').isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.surfaceDark,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.sticky_note_2_outlined,
                      size: 14, color: AppTheme.textMuted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Coordinator: ${item.facultyNote}',
                        style: const TextStyle(
                            color: AppTheme.textSecondary, fontSize: 12)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
