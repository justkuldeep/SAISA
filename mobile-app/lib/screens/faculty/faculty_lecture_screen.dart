import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/attendance_service.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../core/theme/app_theme.dart';

// ── Branch colour map ─────────────────────────────────────────────────────────

Color _branchColor(String branch) {
  switch (branch.toUpperCase()) {
    case 'AIML':
      return AppTheme.primary;
    case 'CS':
      return AppTheme.secondary;
    case 'DS':
      return AppTheme.accent;
    case 'EC':
      return AppTheme.warning;
    case 'IT':
      return AppTheme.info;
    default:
      return AppTheme.textMuted;
  }
}

// =============================================================================
// Entry screen — two tabs: Take Attendance | History
// =============================================================================

class FacultyLectureScreen extends StatefulWidget {
  const FacultyLectureScreen({super.key});

  @override
  State<FacultyLectureScreen> createState() => _FacultyLectureScreenState();
}

class _FacultyLectureScreenState extends State<FacultyLectureScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBarWithNotifications(title: 'Lecture Attendance'),
      body: Column(
        children: [
          Container(
            color: AppTheme.surfaceDark,
            child: TabBar(
              controller: _tabCtrl,
              indicatorColor: AppTheme.primary,
              labelColor: AppTheme.primary,
              unselectedLabelColor: AppTheme.textMuted,
              tabs: const [
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.edit_note_rounded, size: 17),
                      SizedBox(width: 6),
                      Text('Take Attendance'),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.history_rounded, size: 17),
                      SizedBox(width: 6),
                      Text('History'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: const [
                _TakeAttendanceTab(),
                _HistoryTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Tab 1 — Take Attendance
// Step 1: Configure (subject, branch, classType, semester, date)
// Step 2: Mark each student P / A / L
// =============================================================================

class _TakeAttendanceTab extends StatefulWidget {
  const _TakeAttendanceTab();

  @override
  State<_TakeAttendanceTab> createState() => _TakeAttendanceTabState();
}

class _TakeAttendanceTabState extends State<_TakeAttendanceTab> {
  final _service = AttendanceService();
  final _subjectCtrl = TextEditingController();

  // Config state
  String _classType = 'theory';
  int _semester = 6;
  String? _branch;
  DateTime _date = DateTime.now();

  // Branch + subject helpers
  List<String> _branchOptions = [];
  List<String> _subjectSuggestions = [];
  String? _assignedSubject; // non-null = DB assigned, field is locked
  bool _loadingBranches = false;
  bool _showSubjectSuggestions = false;

  // Step 1 -> Step 2
  bool _configured = false;

  // Students + status map
  List<Map<String, dynamic>> _students = [];
  Map<String, String> _statusMap = {};
  bool _loadingStudents = false;
  bool _saving = false;
  bool _alreadyMarked = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchBranches();
    _subjectCtrl.addListener(() {
      setState(() => _showSubjectSuggestions =
          _subjectCtrl.text.isEmpty && _subjectSuggestions.isNotEmpty);
    });
  }

  @override
  void dispose() {
    _subjectCtrl.dispose();
    super.dispose();
  }

  // ── Fetch branches for current semester ──────────────────────────────────

  Future<void> _fetchBranches() async {
    setState(() => _loadingBranches = true);
    try {
      final branches = await _service.getLectureBranches(semester: _semester);
      setState(() {
        _branchOptions = branches.map((b) => b['name'].toString()).toList();
        if (_branchOptions.length == 1) {
          _branch = _branchOptions.first;
          _fetchSubjectSuggestions();
        }
        _loadingBranches = false;
      });
    } catch (_) {
      setState(() => _loadingBranches = false);
    }
  }

  // ── Fetch subject for sem+branch (DB first, fallback to list) ───────────

  Future<void> _fetchSubjectSuggestions() async {
    if (_branch == null) return;
    try {
      // Check if this faculty has a DB assignment for this sem+branch
      final data = await _service.getMySubjectAssignment(
        semester: _semester,
        branch: _branch!,
      );

      final hasAssignment = data['hasAssignment'] == true;
      final assignments =
          (data['assignments'] as List? ?? []).cast<Map<String, dynamic>>();

      if (hasAssignment && assignments.isNotEmpty) {
        // Auto-fill + lock the subject
        final first = assignments.first;
        final subject = first['subject']?.toString() ?? '';
        final classType = first['classType']?.toString() ?? 'theory';
        setState(() {
          _assignedSubject = subject;
          _subjectCtrl.text = subject;
          _subjectCtrl.selection =
              TextSelection.fromPosition(TextPosition(offset: subject.length));
          _classType = classType;
          _subjectSuggestions = assignments
              .map((a) => a['subject']?.toString() ?? '')
              .where((s) => s.isNotEmpty)
              .toList();
          _showSubjectSuggestions = false;
        });
        return;
      }

      // No DB assignment — show suggestion chips only
      setState(() => _assignedSubject = null);
      final subjects = await _service.getLectureSubjectList(
        semester: _semester,
        branch: _branch,
      );
      setState(() {
        _subjectSuggestions = subjects;
        _showSubjectSuggestions =
            _subjectCtrl.text.isEmpty && subjects.isNotEmpty;
      });
    } catch (_) {}
  }

  // ── Load students + existing session ────────────────────────────────────

  Future<void> _loadSession() async {
    final subject = _subjectCtrl.text.trim();
    if (subject.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Please enter a subject name.'),
        backgroundColor: AppTheme.warning,
      ));
      return;
    }
    if (_branch == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Please select a branch.'),
        backgroundColor: AppTheme.warning,
      ));
      return;
    }

    setState(() {
      _loadingStudents = true;
      _error = null;
    });

    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_date);
      final results = await Future.wait([
        _service.getLectureStudents(_semester, branch: _branch),
        _service.getLectureSession(
          subject: subject,
          classType: _classType,
          date: dateStr,
          semester: _semester,
        ),
      ]);

      final students = (results[0] as List).cast<Map<String, dynamic>>();
      final session = results[1] as Map<String, dynamic>;

      final Map<String, String> statusMap = {
        for (final s in students) s['_id'].toString(): 'present',
      };

      if (session['alreadyMarked'] == true) {
        final records = session['records'] as List? ?? [];
        for (final rec in records) {
          final studentId = (rec['student'] is Map)
              ? rec['student']['_id']?.toString()
              : rec['student']?.toString();
          if (studentId != null) {
            statusMap[studentId] = rec['status']?.toString() ?? 'present';
          }
        }
      }

      setState(() {
        _students = students;
        _statusMap = statusMap;
        _alreadyMarked = session['alreadyMarked'] == true;
        _configured = true;
        _loadingStudents = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loadingStudents = false;
      });
    }
  }

  // ── Bulk actions ─────────────────────────────────────────────────────────

  void _markAll(String status) {
    setState(() {
      for (final s in _students) {
        _statusMap[s['_id'].toString()] = status;
      }
    });
  }

  // ── Save session ─────────────────────────────────────────────────────────

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_date);
      final records = _students.map((s) {
        final id = s['_id'].toString();
        return {'studentId': id, 'status': _statusMap[id] ?? 'present'};
      }).toList();

      final result = await _service.saveLectureSession(
        subject: _subjectCtrl.text.trim(),
        classType: _classType,
        date: dateStr,
        semester: _semester,
        records: records,
      );

      if (mounted) {
        final count = result['count'] ?? _students.length;
        final present = result['present'] ?? 0;
        final absent = result['absent'] ?? 0;
        final late = result['late'] ?? 0;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Saved $count records — P:$present A:$absent L:$late'),
          backgroundColor: AppTheme.success,
        ));
        setState(() => _alreadyMarked = true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.toString()),
          backgroundColor: AppTheme.error,
        ));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ── Date picker ──────────────────────────────────────────────────────────

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AppTheme.primary,
            surface: AppTheme.cardDark,
            onSurface: AppTheme.textPrimary,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _date = picked;
        if (_configured) {
          _configured = false;
          _students = [];
          _statusMap = {};
        }
      });
    }
  }

  int get _presentCount =>
      _statusMap.values.where((v) => v == 'present').length;
  int get _absentCount => _statusMap.values.where((v) => v == 'absent').length;
  int get _lateCount => _statusMap.values.where((v) => v == 'late').length;

  @override
  Widget build(BuildContext context) {
    return _configured ? _buildMarkingView() : _buildConfigView();
  }

  // ── Step 1: Config view ──────────────────────────────────────────────────

  Widget _buildConfigView() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1A1A4E), AppTheme.primary],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Row(
              children: [
                Icon(Icons.class_rounded, color: Colors.white, size: 28),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Configure Session',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700)),
                      SizedBox(height: 2),
                      Text('Branch · Subject · Type · Semester · Date',
                          style:
                              TextStyle(color: Colors.white70, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // ── Branch selector ──────────────────────────────────────────────
          const _FieldLabel('Branch *'),
          const SizedBox(height: 8),
          _loadingBranches
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppTheme.primary),
                  ),
                )
              : _branchOptions.isEmpty
                  ? Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.cardDark,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.borderDark),
                      ),
                      child: const Text('No branches found for this semester.',
                          style: TextStyle(
                              color: AppTheme.textMuted, fontSize: 13)),
                    )
                  : Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: _branchOptions.map((b) {
                        final sel = _branch == b;
                        final color = _branchColor(b);
                        return GestureDetector(
                          onTap: () {
                            setState(() => _branch = b);
                            _fetchSubjectSuggestions();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 10),
                            decoration: BoxDecoration(
                              color: sel
                                  ? color.withValues(alpha: 0.15)
                                  : AppTheme.cardDark,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: sel ? color : AppTheme.borderDark,
                                  width: sel ? 1.5 : 1),
                            ),
                            child: Text(b,
                                style: TextStyle(
                                    color: sel ? color : AppTheme.textSecondary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14)),
                          ),
                        );
                      }).toList(),
                    ),

          const SizedBox(height: 20),

          // ── Subject ──────────────────────────────────────────────────────
          const _FieldLabel('Subject *'),
          const SizedBox(height: 8),
          // Show lock banner if auto-assigned from DB
          if (_assignedSubject != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.success.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: AppTheme.success.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_rounded,
                      color: AppTheme.success, size: 14),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Auto-assigned: $_assignedSubject',
                      style: const TextStyle(
                          color: AppTheme.success,
                          fontSize: 12,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  GestureDetector(
                    onTap: () {
                      setState(() {
                        _assignedSubject = null;
                        _subjectCtrl.clear();
                      });
                    },
                    child: const Icon(Icons.edit_rounded,
                        color: AppTheme.success, size: 14),
                  ),
                ],
              ),
            ),
          TextField(
            controller: _subjectCtrl,
            textCapitalization: TextCapitalization.words,
            readOnly: _assignedSubject != null,
            decoration: InputDecoration(
              hintText: 'e.g. Machine Learning, Minor Project…',
              prefixIcon: Icon(
                _assignedSubject != null
                    ? Icons.lock_rounded
                    : Icons.subject_rounded,
                color: _assignedSubject != null
                    ? AppTheme.success
                    : AppTheme.textMuted,
              ),
              filled: true,
              fillColor: _assignedSubject != null
                  ? AppTheme.success.withValues(alpha: 0.05)
                  : AppTheme.cardDark,
            ),
            onTap: () {
              if (_assignedSubject != null) return;
              setState(() => _showSubjectSuggestions =
                  _subjectCtrl.text.isEmpty && _subjectSuggestions.isNotEmpty);
            },
          ),
          // Subject suggestion chips
          if (_showSubjectSuggestions && _subjectSuggestions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.surfaceDark,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderDark),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Quick select:',
                      style:
                          TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _subjectSuggestions
                        .map((s) => GestureDetector(
                              onTap: () {
                                _subjectCtrl.text = s;
                                _subjectCtrl.selection =
                                    TextSelection.fromPosition(
                                        TextPosition(offset: s.length));
                                setState(() => _showSubjectSuggestions = false);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color:
                                      AppTheme.primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                      color: AppTheme.primary
                                          .withValues(alpha: 0.3)),
                                ),
                                child: Text(s,
                                    style: const TextStyle(
                                        color: AppTheme.primary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500)),
                              ),
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),

          // ── Class type ───────────────────────────────────────────────────
          const _FieldLabel('Class Type'),
          const SizedBox(height: 8),
          Row(
            children: [
              _TypeChip(
                label: 'Theory',
                icon: Icons.menu_book_rounded,
                selected: _classType == 'theory',
                color: AppTheme.primary,
                onTap: () => setState(() => _classType = 'theory'),
              ),
              const SizedBox(width: 12),
              _TypeChip(
                label: 'Lab / Practical',
                icon: Icons.science_rounded,
                selected: _classType == 'practical',
                color: AppTheme.secondary,
                onTap: () => setState(() => _classType = 'practical'),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // ── Semester ─────────────────────────────────────────────────────
          const _FieldLabel('Semester'),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(8, (i) {
                final s = i + 1;
                final sel = _semester == s;
                return GestureDetector(
                  onTap: () {
                    setState(() {
                      _semester = s;
                      _branch = null;
                      _branchOptions = [];
                      _subjectSuggestions = [];
                      _assignedSubject = null;
                      _subjectCtrl.clear();
                    });
                    _fetchBranches();
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.only(right: 8),
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: sel ? AppTheme.primary : AppTheme.cardDark,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: sel ? AppTheme.primary : AppTheme.borderDark),
                    ),
                    child: Center(
                      child: Text('$s',
                          style: TextStyle(
                              color:
                                  sel ? Colors.white : AppTheme.textSecondary,
                              fontWeight: FontWeight.w700,
                              fontSize: 15)),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 20),

          // ── Date ─────────────────────────────────────────────────────────
          const _FieldLabel('Date'),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: _pickDate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppTheme.cardDark,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderDark),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today_rounded,
                      color: AppTheme.primary, size: 20),
                  const SizedBox(width: 12),
                  Text(
                    DateFormat('EEEE, dd MMMM yyyy').format(_date),
                    style: const TextStyle(
                        color: AppTheme.textPrimary, fontSize: 14),
                  ),
                  const Spacer(),
                  const Icon(Icons.chevron_right_rounded,
                      color: AppTheme.textMuted, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(height: 32),

          // ── Proceed button ───────────────────────────────────────────────
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _loadingStudents ? null : _loadSession,
              icon: _loadingStudents
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.arrow_forward_rounded),
              label: Text(_loadingStudents
                  ? 'Loading…'
                  : _branch != null
                      ? 'Load $_branch · Sem $_semester Students'
                      : 'Load Students & Proceed'),
            ),
          ),

          if (_error != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: AppTheme.error.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline,
                      color: AppTheme.error, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_error!,
                        style: const TextStyle(
                            color: AppTheme.error, fontSize: 12)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Step 2: Marking view ─────────────────────────────────────────────────

  Widget _buildMarkingView() {
    final branchColor =
        _branch != null ? _branchColor(_branch!) : AppTheme.primary;

    return Column(
      children: [
        // Session info bar
        Container(
          color: AppTheme.surfaceDark,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => setState(() {
                  _configured = false;
                  _students = [];
                  _statusMap = {};
                }),
                child: const Icon(Icons.arrow_back_ios_new_rounded,
                    color: AppTheme.textMuted, size: 16),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _subjectCtrl.text.trim(),
                      style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${_classType[0].toUpperCase()}${_classType.substring(1)} · Sem $_semester · ${DateFormat('dd MMM yyyy').format(_date)}',
                      style: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              // Branch badge
              if (_branch != null)
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: branchColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: branchColor.withValues(alpha: 0.4)),
                  ),
                  child: Text(_branch!,
                      style: TextStyle(
                          color: branchColor,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ),
              if (_alreadyMarked)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text('Editing',
                      style: TextStyle(
                          color: AppTheme.warning,
                          fontSize: 11,
                          fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ),

        // Stats bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: AppTheme.bgDark,
          child: Row(
            children: [
              _StatPill('Present', _presentCount, AppTheme.success),
              const SizedBox(width: 8),
              _StatPill('Absent', _absentCount, AppTheme.error),
              const SizedBox(width: 8),
              _StatPill('Late', _lateCount, AppTheme.warning),
              const Spacer(),
              Text('${_students.length} students',
                  style:
                      const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
            ],
          ),
        ),

        // Bulk action bar
        Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          color: AppTheme.surfaceDark,
          child: Row(
            children: [
              const Text('Mark all:',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
              const SizedBox(width: 10),
              _BulkBtn('Present', AppTheme.success, () => _markAll('present')),
              const SizedBox(width: 8),
              _BulkBtn('Absent', AppTheme.error, () => _markAll('absent')),
              const SizedBox(width: 8),
              _BulkBtn('Late', AppTheme.warning, () => _markAll('late')),
            ],
          ),
        ),

        // Student list
        Expanded(
          child: _students.isEmpty
              ? const Center(
                  child: Text('No students found.',
                      style: TextStyle(color: AppTheme.textSecondary)))
              : Stack(
                  children: [
                    ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
                      itemCount: _students.length,
                      itemBuilder: (_, i) {
                        final s = _students[i];
                        final id = s['_id'].toString();
                        return _StudentRow(
                          student: s,
                          status: _statusMap[id] ?? 'present',
                          index: i + 1,
                          onStatus: (ns) => setState(() => _statusMap[id] = ns),
                        );
                      },
                    ),
                    // AI Assist FAB
                    Positioned(
                      bottom: 16,
                      right: 16,
                      child: FloatingActionButton.extended(
                        heroTag: 'ai_assist',
                        onPressed: _openAiAssist,
                        backgroundColor: const Color(0xFF6C63FF),
                        icon: const Icon(Icons.auto_awesome_rounded,
                            color: Colors.white, size: 18),
                        label: const Text('AI Assist',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13)),
                      ),
                    ),
                  ],
                ),
        ),

        // Save button
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          decoration: const BoxDecoration(
            color: AppTheme.surfaceDark,
            border: Border(top: BorderSide(color: AppTheme.borderDark)),
          ),
          child: SafeArea(
            top: false,
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _saving ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_rounded),
                label: Text(_saving
                    ? 'Saving...'
                    : _alreadyMarked
                        ? 'Update Session (${_students.length} students)'
                        : 'Save Session (${_students.length} students)'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ── Open AI Assist ───────────────────────────────────────────────────────

  void _openAiAssist() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.cardDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _AiAssistSheet(
        students: _students,
        semester: _semester,
        subject: _subjectCtrl.text.trim(),
        classType: _classType,
        date: DateFormat('yyyy-MM-dd').format(_date),
        service: _service,
        onApply: (Map<String, String> newStatuses, bool autoSave) {
          setState(() {
            for (final e in newStatuses.entries) {
              _statusMap[e.key] = e.value;
            }
          });
          if (autoSave) _save();
        },
      ),
    );
  }
}

// =============================================================================
// Tab 2 — History
// =============================================================================

class _HistoryTab extends StatefulWidget {
  const _HistoryTab();
  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab> {
  final _service = AttendanceService();
  List<Map<String, dynamic>> _sessions = [];
  bool _loading = true;
  String? _error;
  int _page = 1;
  bool _hasMore = true;
  bool _loadingMore = false;
  String? _filterSubject;
  String? _filterClassType;
  int? _filterSemester;
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollCtrl.position.pixels >=
            _scrollCtrl.position.maxScrollExtent - 200 &&
        !_loadingMore &&
        _hasMore) {
      _loadMore();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _page = 1;
    });
    try {
      final data = await _service.getLectureHistory(
        subject: _filterSubject,
        classType: _filterClassType,
        semester: _filterSemester,
        page: 1,
      );
      final raw =
          (data['sessions'] as List? ?? []).cast<Map<String, dynamic>>();
      final total = (data['pagination']?['total'] as num?)?.toInt() ?? 0;
      setState(() {
        _sessions = raw;
        _hasMore = raw.length < total;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final data = await _service.getLectureHistory(
        subject: _filterSubject,
        classType: _filterClassType,
        semester: _filterSemester,
        page: nextPage,
      );
      final raw =
          (data['sessions'] as List? ?? []).cast<Map<String, dynamic>>();
      final total = (data['pagination']?['total'] as num?)?.toInt() ?? 0;
      setState(() {
        _sessions.addAll(raw);
        _page = nextPage;
        _hasMore = _sessions.length < total;
        _loadingMore = false;
      });
    } catch (_) {
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: AppTheme.surfaceDark,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ...[null, 1, 2, 3, 4, 5, 6, 7, 8].map((s) {
                  final label = s == null ? 'All Sems' : 'Sem $s';
                  final sel = _filterSemester == s;
                  return GestureDetector(
                    onTap: () {
                      setState(() => _filterSemester = s);
                      _load();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: sel ? AppTheme.primary : AppTheme.cardDark,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color:
                                sel ? AppTheme.primary : AppTheme.borderDark),
                      ),
                      child: Text(label,
                          style: TextStyle(
                              color:
                                  sel ? Colors.white : AppTheme.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500)),
                    ),
                  );
                }),
                const SizedBox(width: 4),
                ...[null, 'theory', 'practical'].map((ct) {
                  final label = ct == null
                      ? 'All Types'
                      : ct == 'theory'
                          ? 'Theory'
                          : 'Lab';
                  final sel = _filterClassType == ct;
                  return GestureDetector(
                    onTap: () {
                      setState(() => _filterClassType = ct);
                      _load();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: sel ? AppTheme.secondary : AppTheme.cardDark,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color:
                                sel ? AppTheme.secondary : AppTheme.borderDark),
                      ),
                      child: Text(label,
                          style: TextStyle(
                              color:
                                  sel ? Colors.black : AppTheme.textSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w500)),
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: LoadingShimmer(itemCount: 6, itemHeight: 80))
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
                                  color: AppTheme.textSecondary),
                              textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          OutlinedButton(
                              onPressed: _load, child: const Text('Retry')),
                        ]))
                  : _sessions.isEmpty
                      ? const Center(
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                              Icon(Icons.history_rounded,
                                  color: AppTheme.textMuted, size: 56),
                              SizedBox(height: 14),
                              Text('No lecture sessions found.',
                                  style:
                                      TextStyle(color: AppTheme.textSecondary)),
                              SizedBox(height: 6),
                              Text('Take attendance first to see history here.',
                                  style: TextStyle(
                                      color: AppTheme.textMuted, fontSize: 12)),
                            ]))
                      : RefreshIndicator(
                          onRefresh: _load,
                          color: AppTheme.primary,
                          backgroundColor: AppTheme.cardDark,
                          child: ListView.separated(
                            controller: _scrollCtrl,
                            padding: const EdgeInsets.all(14),
                            itemCount:
                                _sessions.length + (_loadingMore ? 1 : 0),
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              if (i == _sessions.length) {
                                return const Center(
                                    child: Padding(
                                  padding: EdgeInsets.all(12),
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: AppTheme.primary),
                                ));
                              }
                              return _SessionHistoryCard(session: _sessions[i]);
                            },
                          ),
                        ),
        ),
      ],
    );
  }
}

// =============================================================================
// Reusable Widgets
// =============================================================================

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);
  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(
          color: AppTheme.textSecondary,
          fontSize: 13,
          fontWeight: FontWeight.w500));
}

class _TypeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _TypeChip(
      {required this.label,
      required this.icon,
      required this.selected,
      required this.color,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? color.withValues(alpha: 0.15) : AppTheme.cardDark,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected ? color : AppTheme.borderDark,
                width: selected ? 1.5 : 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  color: selected ? color : AppTheme.textMuted, size: 18),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                      color: selected ? color : AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  const _StatPill(this.label, this.count, this.color);
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text('$count $label',
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

class _BulkBtn extends StatelessWidget {
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _BulkBtn(this.label, this.color, this.onTap);
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Text(label,
            style: TextStyle(
                color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      ),
    );
  }
}

class _StudentRow extends StatelessWidget {
  final Map<String, dynamic> student;
  final String status;
  final int index;
  final ValueChanged<String> onStatus;
  const _StudentRow(
      {required this.student,
      required this.status,
      required this.index,
      required this.onStatus});

  Color get _statusColor {
    switch (status) {
      case 'absent':
        return AppTheme.error;
      case 'late':
        return AppTheme.warning;
      default:
        return AppTheme.success;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _statusColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _statusColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          SizedBox(
              width: 28,
              child: Text('$index',
                  style: const TextStyle(
                      color: AppTheme.textMuted, fontSize: 12))),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: _statusColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: Text(
                (student['name'] as String? ?? 'S').isNotEmpty
                    ? (student['name'] as String)[0].toUpperCase()
                    : 'S',
                style: TextStyle(
                    color: _statusColor,
                    fontSize: 14,
                    fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(student['name'] ?? '',
                  style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
              if ((student['enrollmentNumber'] as String?)?.isNotEmpty == true)
                Text(student['enrollmentNumber'],
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 11)),
            ]),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _StatusBtn('P', 'present', AppTheme.success, status, onStatus),
              const SizedBox(width: 5),
              _StatusBtn('A', 'absent', AppTheme.error, status, onStatus),
              const SizedBox(width: 5),
              _StatusBtn('L', 'late', AppTheme.warning, status, onStatus),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusBtn extends StatelessWidget {
  final String label, value, current;
  final Color color;
  final ValueChanged<String> onTap;
  const _StatusBtn(
      this.label, this.value, this.color, this.current, this.onTap);
  @override
  Widget build(BuildContext context) {
    final sel = current == value;
    return GestureDetector(
      onTap: () => onTap(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: sel ? color : AppTheme.bgDark,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: sel ? color : AppTheme.borderDark, width: sel ? 0 : 1),
        ),
        child: Center(
          child: Text(label,
              style: TextStyle(
                  color: sel ? Colors.white : AppTheme.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}

class _SessionHistoryCard extends StatelessWidget {
  final Map<String, dynamic> session;
  const _SessionHistoryCard({required this.session});
  @override
  Widget build(BuildContext context) {
    final subject = session['subject'] ?? '';
    final classType = session['classType'] ?? 'theory';
    final dateStr = session['date'] ?? '';
    final semester = session['semester'] ?? '';
    final total = (session['total'] as num?)?.toInt() ?? 0;
    final present = (session['present'] as num?)?.toInt() ?? 0;
    final absent = (session['absent'] as num?)?.toInt() ?? 0;
    final late = (session['late'] as num?)?.toInt() ?? 0;
    final pct = (session['percentage'] as num?)?.toInt() ?? 0;
    final isLab = classType == 'practical';
    final color = isLab ? AppTheme.secondary : AppTheme.primary;
    final barColor = pct >= 75
        ? AppTheme.success
        : pct >= 50
            ? AppTheme.warning
            : AppTheme.error;

    String formattedDate = dateStr;
    try {
      formattedDate =
          DateFormat('EEE, dd MMM yyyy').format(DateTime.parse(dateStr));
    } catch (_) {}

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.cardDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderDark),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(isLab ? Icons.science_rounded : Icons.menu_book_rounded,
                color: color, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(subject,
                    style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                Text(
                    '${isLab ? 'Lab' : 'Theory'} · Sem $semester · $formattedDate',
                    style: const TextStyle(
                        color: AppTheme.textMuted, fontSize: 11)),
              ])),
          Text('$pct%',
              style: TextStyle(
                  color: barColor, fontSize: 18, fontWeight: FontWeight.w800)),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct / 100,
            backgroundColor: barColor.withValues(alpha: 0.12),
            valueColor: AlwaysStoppedAnimation(barColor),
            minHeight: 4,
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          _MiniStat('P', present, AppTheme.success),
          const SizedBox(width: 6),
          _MiniStat('A', absent, AppTheme.error),
          const SizedBox(width: 6),
          if (late > 0) _MiniStat('L', late, AppTheme.warning),
          const Spacer(),
          Text('$total students',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 11)),
        ]),
      ]),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  const _MiniStat(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text('$label: $value',
          style: TextStyle(
              color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

// =============================================================================
// GEMINI AI ATTENDANCE AGENT
// =============================================================================

class _ChatMsg {
  final bool isAgent;
  final String text;
  final Map<String, dynamic>? parseResult;
  final bool isThinking;
  const _ChatMsg(
      {required this.isAgent,
      required this.text,
      this.parseResult,
      this.isThinking = false});
}

class _AiAssistSheet extends StatefulWidget {
  final List<Map<String, dynamic>> students;
  final int semester;
  final String subject;
  final String classType;
  final String date;
  final AttendanceService service;
  final void Function(Map<String, String> statuses, bool autoSave) onApply;

  const _AiAssistSheet(
      {required this.students,
      required this.semester,
      required this.subject,
      required this.classType,
      required this.date,
      required this.service,
      required this.onApply});

  @override
  State<_AiAssistSheet> createState() => _AiAssistSheetState();
}

class _AiAssistSheetState extends State<_AiAssistSheet> {
  final _promptCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final List<_ChatMsg> _messages = [];
  bool _thinking = false;

  @override
  void initState() {
    super.initState();
    _messages.add(const _ChatMsg(
      isAgent: true,
      text: 'Hi! I\'m powered by Gemini AI.\n\n'
          'Tell me who is present, absent, or late:\n\n'
          '• "Only Kuldeep, Arpit, and roll 5 are present"\n'
          '• "Absent: 12, 37, Anshika, 0818CL231020"\n'
          '• "Late: 7, 15, Priya Sharma"\n\n'
          'I understand names, serial numbers, and enrollment numbers.',
    ));
  }

  @override
  void dispose() {
    _promptCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(_scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _send() async {
    final text = _promptCtrl.text.trim();
    if (text.isEmpty || _thinking) return;
    _promptCtrl.clear();

    setState(() {
      _messages.add(_ChatMsg(isAgent: false, text: text));
      _thinking = true;
      _messages
          .add(const _ChatMsg(isAgent: true, text: '...', isThinking: true));
    });
    _scrollToBottom();

    try {
      final result = await widget.service
          .aiParseAttendance(prompt: text, semester: widget.semester);

      final counts = result['counts'] as Map<String, dynamic>? ?? {};
      final mode = result['mode']?.toString() ?? '';
      final reasoning = result['reasoning']?.toString() ?? '';
      final unresolved = (result['unresolved'] as List? ?? [])
          .map((e) => e.toString())
          .toList();

      final present = (counts['present'] as num?)?.toInt() ?? 0;
      final absent = (counts['absent'] as num?)?.toInt() ?? 0;
      final late = (counts['late'] as num?)?.toInt() ?? 0;

      String modeLabel;
      switch (mode) {
        case 'present_list':
          modeLabel = 'Listed students PRESENT, rest ABSENT';
          break;
        case 'absent_list':
          modeLabel = 'Listed students ABSENT, rest PRESENT';
          break;
        case 'late_list':
          modeLabel = 'Listed students LATE, rest PRESENT';
          break;
        default:
          modeLabel = 'Full explicit list';
      }

      final summary = StringBuffer();
      summary.writeln('$reasoning');
      summary.writeln();
      summary.writeln('Mode: $modeLabel');
      summary.writeln('Present: $present | Absent: $absent | Late: $late');
      if (unresolved.isNotEmpty) {
        summary.writeln();
        summary.writeln('Could not identify: ${unresolved.join(', ')}');
      }

      final preview = result['preview'] as List? ?? [];
      final statusMap = <String, String>{};
      for (final p in preview) {
        final id = (p['studentId'] ?? p['_id'])?.toString();
        final status = p['status']?.toString() ?? 'present';
        if (id != null) statusMap[id] = status;
      }

      setState(() {
        _messages.removeWhere((m) => m.isThinking);
        _thinking = false;
        _messages.add(_ChatMsg(
          isAgent: true,
          text: summary.toString().trim(),
          parseResult: {'statusMap': statusMap, 'preview': preview},
        ));
      });
      _scrollToBottom();
    } catch (e) {
      setState(() {
        _messages.removeWhere((m) => m.isThinking);
        _thinking = false;
        _messages.add(_ChatMsg(
          isAgent: true,
          text: 'Error: ${e.toString().replaceAll('Exception: ', '')}',
        ));
      });
      _scrollToBottom();
    }
  }

  void _applyResult(Map<String, dynamic> parseResult,
      {required bool autoSave}) {
    final statusMap = Map<String, String>.from(
      (parseResult['statusMap'] as Map? ?? {})
          .map((k, v) => MapEntry(k.toString(), v.toString())),
    );
    Navigator.of(context).pop();
    widget.onApply(statusMap, autoSave);
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.82;
    final bottomPad = MediaQuery.of(context).viewInsets.bottom;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomPad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: AppTheme.borderDark,
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [Color(0xFF6C63FF), Color(0xFF4B44CC)]),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.auto_awesome_rounded,
                        color: Colors.white, size: 18),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Gemini Attendance Agent',
                              style: TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700)),
                          Text('Natural language to attendance',
                              style: TextStyle(
                                  color: AppTheme.textMuted, fontSize: 11)),
                        ]),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Color(0xFF6C63FF).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('${widget.students.length} students',
                        style: const TextStyle(
                            color: Color(0xFF6C63FF),
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, color: AppTheme.borderDark),
            Expanded(
              child: ListView.builder(
                controller: _scrollCtrl,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length,
                itemBuilder: (_, i) {
                  final msg = _messages[i];
                  return _ChatBubble(
                    msg: msg,
                    onApply: msg.parseResult != null
                        ? (autoSave) =>
                            _applyResult(msg.parseResult!, autoSave: autoSave)
                        : null,
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              decoration: const BoxDecoration(
                color: AppTheme.surfaceDark,
                border: Border(top: BorderSide(color: AppTheme.borderDark)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _promptCtrl,
                      maxLines: 3,
                      minLines: 1,
                      textCapitalization: TextCapitalization.sentences,
                      enabled: !_thinking,
                      decoration: InputDecoration(
                        hintText: _thinking
                            ? 'Gemini is thinking...'
                            : 'e.g. "Only Kuldeep, 5, and Arpit are present"',
                        hintStyle: const TextStyle(color: AppTheme.textMuted),
                        filled: true,
                        fillColor: AppTheme.cardDark,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                            borderSide:
                                const BorderSide(color: AppTheme.borderDark)),
                        enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                            borderSide:
                                const BorderSide(color: AppTheme.borderDark)),
                        focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                            borderSide: const BorderSide(
                                color: Color(0xFF6C63FF), width: 1.5)),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: _thinking ? null : _send,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: _thinking
                              ? [
                                  Color(0xFF6C63FF).withValues(alpha: 0.4),
                                  Color(0xFF4B44CC).withValues(alpha: 0.4)
                                ]
                              : const [Color(0xFF6C63FF), Color(0xFF4B44CC)],
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: _thinking
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.send_rounded,
                              color: Colors.white, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final _ChatMsg msg;
  final void Function(bool autoSave)? onApply;
  const _ChatBubble({required this.msg, this.onApply});

  @override
  Widget build(BuildContext context) {
    if (!msg.isAgent) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            color: Color(0xFF6C63FF),
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: Text(msg.text,
              style: const TextStyle(color: Colors.white, fontSize: 14)),
        ),
      );
    }

    if (msg.isThinking) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, right: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppTheme.surfaceDark,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(4),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
              bottomRight: Radius.circular(16),
            ),
            border: Border.all(color: AppTheme.borderDark),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: const [
            SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Color(0xFF6C63FF))),
            SizedBox(width: 10),
            Text('Gemini is thinking...',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
          ]),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, right: 20),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [Color(0xFF6C63FF), Color(0xFF4B44CC)]),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.auto_awesome_rounded,
                color: Colors.white, size: 14),
          ),
          const SizedBox(width: 8),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceDark,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(4),
                    topRight: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                    bottomRight: Radius.circular(16),
                  ),
                  border: Border.all(color: AppTheme.borderDark),
                ),
                child: Text(msg.text,
                    style: const TextStyle(
                        color: AppTheme.textPrimary, fontSize: 13)),
              ),
              if (onApply != null) ...[
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => onApply!(false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF6C63FF).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: const Color(0xFF6C63FF)
                                  .withValues(alpha: 0.35)),
                        ),
                        child: const Center(
                            child: Text('Apply',
                                style: TextStyle(
                                    color: Color(0xFF6C63FF),
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700))),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => onApply!(true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                              colors: [Color(0xFF6C63FF), Color(0xFF4B44CC)]),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Center(
                            child: Text('Apply & Save',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700))),
                      ),
                    ),
                  ),
                ]),
              ],
            ]),
          ),
        ]),
      ),
    );
  }
}
