import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/file_download.dart';
import '../../services/report_service.dart';

/// Feature 4 / Limitation 6 — async, non-blocking CSV report generation.
///
/// The coordinator enqueues a job (queued → running → completed) and the app
/// polls status without blocking, then renders the finished CSV. Unlike the
/// legacy "freeze-the-system" bulk export, generation runs server-side in a
/// worker.
class CoordinatorReportsScreen extends StatefulWidget {
  const CoordinatorReportsScreen({super.key});

  @override
  State<CoordinatorReportsScreen> createState() =>
      _CoordinatorReportsScreenState();
}

class _CoordinatorReportsScreenState extends State<CoordinatorReportsScreen> {
  final _service = ReportService();

  bool _loadingGroups = true;
  String? _groupsError;
  List<ReportGroup> _groups = [];
  ReportGroup? _group;

  bool _running = false;
  String _jobStatus = ''; // queued | running | completed | failed
  String? _jobError;
  int _rowCount = 0;
  String? _csv;

  @override
  void initState() {
    super.initState();
    _loadGroups();
  }

  Future<void> _loadGroups() async {
    setState(() {
      _loadingGroups = true;
      _groupsError = null;
    });
    try {
      final groups = await _service.getMyReportGroups();
      setState(() {
        _groups = groups;
        _group = groups.isNotEmpty ? groups.first : null;
        _loadingGroups = false;
      });
    } catch (e) {
      setState(() {
        _groupsError = e.toString();
        _loadingGroups = false;
      });
    }
  }

  Future<void> _generate() async {
    if (_group == null) return;
    setState(() {
      _running = true;
      _jobStatus = 'queued';
      _jobError = null;
      _csv = null;
      _rowCount = 0;
    });

    try {
      final jobId = await _service.createReportJob(groupId: _group!.groupId);

      // Poll without blocking the UI (queued → running → completed).
      ReportJobStatus? status;
      for (var i = 0; i < 40; i++) {
        await Future.delayed(const Duration(milliseconds: 1200));
        if (!mounted) return;
        status = await _service.getReportJob(jobId);
        setState(() => _jobStatus = status!.status);
        if (status.isTerminal) break;
      }

      if (status == null || !status.isTerminal) {
        throw 'Report timed out. Please try again.';
      }
      if (status.isFailed) {
        throw status.error.isNotEmpty ? status.error : 'Report generation failed.';
      }

      final csv = await _service.downloadReportCsv(jobId);
      if (!mounted) return;
      setState(() {
        _rowCount = status!.rowCount;
        _csv = csv;
        _running = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _jobError = e.toString();
        _jobStatus = 'failed';
        _running = false;
      });
    }
  }

  String get _csvFilename {
    final label = (_group?.label ?? 'group')
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
        .replaceAll(RegExp(r'(^-|-$)'), '');
    final date = DateFormat('yyyyMMdd').format(DateTime.now());
    return 'saisa-attendance-$label-$date.csv';
  }

  void _download() {
    if (_csv == null) return;
    final ok = downloadTextFile(_csvFilename, _csv!, mime: 'text/csv');
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Downloading $_csvFilename'),
            backgroundColor: AppTheme.success),
      );
    } else {
      // Native platforms (no file/share package) — copy to clipboard instead.
      Clipboard.setData(ClipboardData(text: _csv!));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Download not available here — CSV copied to clipboard.'),
            backgroundColor: AppTheme.info),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBar(title: const Text('Attendance Report (CSV)')),
      body: _loadingGroups
          ? const Center(child: CircularProgressIndicator())
          : _groupsError != null
              ? _errorBody(_groupsError!, _loadGroups)
              : _content(),
    );
  }

  Widget _content() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Generate a consolidated attendance CSV for your group. The report '
            'is built in the background — you can keep using the app while it runs.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 20),

          if (_groups.isEmpty)
            _note('No groups are assigned to you.')
          else ...[
            const Text('Group',
                style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            DropdownButtonFormField<ReportGroup>(
              initialValue: _group,
              isExpanded: true,
              dropdownColor: AppTheme.cardDark,
              items: _groups
                  .map((g) => DropdownMenuItem(
                        value: g,
                        child: Text('${g.label}  (${g.memberCount})',
                            style:
                                const TextStyle(color: AppTheme.textPrimary)),
                      ))
                  .toList(),
              onChanged: _running ? null : (v) => setState(() => _group = v),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _running ? null : _generate,
                icon: _running
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.download_rounded),
                label: Text(_running ? 'Generating…' : 'Generate CSV'),
              ),
            ),
          ],

          if (_jobStatus.isNotEmpty) ...[
            const SizedBox(height: 20),
            _statusRow(),
          ],

          if (_jobError != null) ...[
            const SizedBox(height: 12),
            _note(_jobError!, color: AppTheme.error),
          ],

          if (_csv != null) ...[
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Text('Completed · $_rowCount rows',
                      style: const TextStyle(
                          color: AppTheme.success,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ),
                ElevatedButton.icon(
                  onPressed: _download,
                  icon: const Icon(Icons.save_alt_rounded, size: 18),
                  label: Text(kIsWeb ? 'Download CSV' : 'Copy CSV'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 360),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceDark,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderDark),
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SingleChildScrollView(
                  child: SelectableText(
                    _csv!,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 11.5,
                      fontFamily: 'monospace',
                      height: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text('Long-press to select and copy the CSV.',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
          ],
        ],
      ),
    );
  }

  Widget _statusRow() {
    final steps = ['queued', 'running', 'completed'];
    final isFailed = _jobStatus == 'failed';
    final currentIdx = steps.indexOf(_jobStatus);
    return Row(
      children: steps.asMap().entries.map((e) {
        final done = !isFailed && currentIdx >= e.key;
        final color = isFailed && e.key == steps.length - 1
            ? AppTheme.error
            : done
                ? AppTheme.success
                : AppTheme.textMuted;
        final label = isFailed && e.key == steps.length - 1 ? 'failed' : e.value;
        return Expanded(
          child: Row(
            children: [
              Icon(
                done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label[0].toUpperCase() + label.substring(1),
                  style: TextStyle(color: color, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _note(String text, {Color color = AppTheme.textSecondary}) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Text(text, style: TextStyle(color: color, fontSize: 13)),
      );

  Widget _errorBody(String error, VoidCallback onRetry) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppTheme.error, size: 48),
              const SizedBox(height: 12),
              Text(error,
                  style: const TextStyle(color: AppTheme.textSecondary),
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
            ],
          ),
        ),
      );
}
