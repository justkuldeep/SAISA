import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../core/theme/app_theme.dart';
import '../../core/network/api_exception.dart';
import '../../providers/auth_provider.dart';
import '../../models/correction_model.dart';
import '../../models/event_model.dart';
import '../../services/correction_service.dart';
import '../../services/event_service.dart';

/// Feature 1 (Solution Approach 1) — the student-facing "raise an attendance
/// query" form. Submits a CorrectionRequest that is auto-routed to the
/// student's group coordinator.
class RaiseCorrectionScreen extends StatefulWidget {
  const RaiseCorrectionScreen({super.key});

  @override
  State<RaiseCorrectionScreen> createState() => _RaiseCorrectionScreenState();
}

class _RaiseCorrectionScreenState extends State<RaiseCorrectionScreen> {
  final _correctionService = CorrectionService();
  final _eventService = EventService();
  final _reasonCtrl = TextEditingController();

  bool _loading = true;
  bool _submitting = false;
  String? _error;

  String _type = 'daily'; // daily | event

  List<CorrectionSubjectOption> _subjects = [];
  CorrectionSubjectOption? _subject;
  DateTime _date = DateTime.now();

  List<EventModel> _events = [];
  EventModel? _event;
  int _day = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final myId = context.read<AuthProvider>().user?.id ?? '';
      final results = await Future.wait([
        _correctionService.getMySubjects(myId),
        _eventService.getMyEvents().catchError((_) => <EventModel>[]),
      ]);
      setState(() {
        _subjects = results[0] as List<CorrectionSubjectOption>;
        _events = results[1] as List<EventModel>;
        _subject = _subjects.isNotEmpty ? _subjects.first : null;
        _event = _events.isNotEmpty ? _events.first : null;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 120)),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    // Validate per type.
    if (_type == 'daily' && _subject == null) {
      _snack('Pick a subject first.', AppTheme.warning);
      return;
    }
    if (_type == 'event' && _event == null) {
      _snack('Pick an event first.', AppTheme.warning);
      return;
    }

    setState(() => _submitting = true);
    try {
      if (_type == 'daily') {
        await _correctionService.createDailyCorrection(
          subjectId: _subject!.subjectId,
          component: _subject!.component,
          attendanceDate: _date,
          reason: _reasonCtrl.text.trim(),
        );
      } else {
        await _correctionService.createEventCorrection(
          eventId: _event!.id,
          day: _event!.durationDays > 1 ? _day : null,
          reason: _reasonCtrl.text.trim(),
        );
      }
      if (!mounted) return;
      _snack('Request submitted to your coordinator.', AppTheme.success);
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      // 409 = duplicate request for the same slot.
      _snack(e.message, AppTheme.error);
    } catch (e) {
      if (!mounted) return;
      _snack('Failed to submit: $e', AppTheme.error);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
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
      appBar: AppBar(title: const Text('Raise Attendance Query')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _errorBody()
              : _form(),
    );
  }

  Widget _errorBody() => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppTheme.error, size: 48),
              const SizedBox(height: 12),
              Text(_error!,
                  style: const TextStyle(color: AppTheme.textSecondary),
                  textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );

  Widget _form() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Disagree with an attendance record? Submit a query and your class '
            'coordinator will review it. Approved queries update your % instantly.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 20),

          // Type toggle
          _label('Query type'),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'daily', label: Text('Class lecture')),
              ButtonSegment(value: 'event', label: Text('Event')),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 20),

          if (_type == 'daily') ..._dailyFields() else ..._eventFields(),

          const SizedBox(height: 20),
          _label('Reason (optional)'),
          const SizedBox(height: 8),
          TextField(
            controller: _reasonCtrl,
            maxLines: 3,
            maxLength: 300,
            decoration: const InputDecoration(
              hintText: 'e.g. I was marked absent but I attended this lecture.',
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _submitting ? null : _submit,
              icon: _submitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_rounded),
              label: Text(_submitting ? 'Submitting…' : 'Submit query'),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _dailyFields() {
    if (_subjects.isEmpty) {
      return [
        _emptyNote('No subjects found for your account yet.'),
      ];
    }
    return [
      _label('Subject'),
      const SizedBox(height: 8),
      DropdownButtonFormField<CorrectionSubjectOption>(
        initialValue: _subject,
        isExpanded: true,
        dropdownColor: AppTheme.cardDark,
        items: _subjects
            .map((s) => DropdownMenuItem(
                  value: s,
                  child: Text('${s.label}  (${s.pct}%)',
                      style: const TextStyle(color: AppTheme.textPrimary)),
                ))
            .toList(),
        onChanged: (v) => setState(() => _subject = v),
      ),
      const SizedBox(height: 16),
      _label('Lecture date'),
      const SizedBox(height: 8),
      InkWell(
        onTap: _pickDate,
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: const InputDecoration(),
          child: Row(
            children: [
              const Icon(Icons.calendar_today_outlined,
                  size: 18, color: AppTheme.textMuted),
              const SizedBox(width: 10),
              Text(DateFormat('EEE, dd MMM yyyy').format(_date),
                  style: const TextStyle(color: AppTheme.textPrimary)),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _eventFields() {
    if (_events.isEmpty) {
      return [
        _emptyNote('You have no events to raise a query against.'),
      ];
    }
    return [
      _label('Event'),
      const SizedBox(height: 8),
      DropdownButtonFormField<EventModel>(
        initialValue: _event,
        isExpanded: true,
        dropdownColor: AppTheme.cardDark,
        items: _events
            .map((e) => DropdownMenuItem(
                  value: e,
                  child: Text(e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppTheme.textPrimary)),
                ))
            .toList(),
        onChanged: (v) => setState(() {
          _event = v;
          _day = 1;
        }),
      ),
      if (_event != null && _event!.durationDays > 1) ...[
        const SizedBox(height: 16),
        _label('Day'),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          initialValue: _day,
          dropdownColor: AppTheme.cardDark,
          items: List.generate(_event!.durationDays, (i) => i + 1)
              .map((d) => DropdownMenuItem(
                    value: d,
                    child: Text('Day $d',
                        style: const TextStyle(color: AppTheme.textPrimary)),
                  ))
              .toList(),
          onChanged: (v) => setState(() => _day = v ?? 1),
        ),
      ],
    ];
  }

  Widget _label(String text) => Text(text,
      style: const TextStyle(
          color: AppTheme.textPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w600));

  Widget _emptyNote(String text) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.borderDark),
        ),
        child: Text(text,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
      );
}
