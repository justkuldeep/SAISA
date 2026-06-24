import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../services/user_service.dart';
import '../../services/attendance_service.dart';
import '../../models/user_model.dart';
import '../../models/attendance_model.dart';
import '../../widgets/app_bar_with_notifications.dart';
import '../../widgets/loading_shimmer.dart';
import '../../core/theme/app_theme.dart';

// ── Branch detection helper ───────────────────────────────────────────────────

/// Derives a branch label from an enrollment number.
/// Returns null if the enrollment number doesn't match any known pattern.
String? branchFromEnrollment(String? enrollment) {
  if (enrollment == null || enrollment.isEmpty) return null;
  final e = enrollment.toUpperCase();
  // CL and AL both map to AIML at this institute (0818CL23... = AIML batch)
  if (e.contains('CL') || e.contains('AL')) return 'AIML';
  if (e.contains('CS')) return 'CS';
  if (e.contains('CD')) return 'DS';
  if (e.contains('EC')) return 'EC';
  if (e.contains('IT')) return 'IT';
  return null;
}

/// All known branches in display order.
const _kBranches = ['AIML', 'CS', 'DS', 'EC', 'IT'];

/// Color per branch for the filter chip accent.
Color _branchColor(String branch) {
  switch (branch) {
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

// ─────────────────────────────────────────────────────────────────────────────

class CoordinatorStudentsScreen extends StatefulWidget {
  const CoordinatorStudentsScreen({super.key});

  @override
  State<CoordinatorStudentsScreen> createState() =>
      _CoordinatorStudentsScreenState();
}

class _CoordinatorStudentsScreenState extends State<CoordinatorStudentsScreen> {
  final _userService = UserService();
  final _searchCtrl = TextEditingController();

  /// All students fetched from API (filtered by semester only).
  List<UserModel> _allStudents = [];

  int? _semesterFilter;
  String? _branchFilter; // null = all branches
  String _searchQuery = '';

  bool _loading = true;
  String? _error;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  // ── Fetch from API (semester filter only — branch is done locally) ─────────

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _userService.getStudents(
        semester: _semesterFilter,
        limit: 500, // fetch more so local branch filter has full data
      );
      setState(() {
        _allStudents = result['students'];
        _total = result['pagination']['total'];
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  // ── Apply branch + search filters locally ─────────────────────────────────

  List<UserModel> get _filtered {
    return _allStudents.where((s) {
      // Branch filter
      if (_branchFilter != null) {
        final b = branchFromEnrollment(s.enrollmentNumber);
        if (b != _branchFilter) return false;
      }
      // Search filter
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final name = s.name.toLowerCase();
        final email = s.email.toLowerCase();
        final enroll = (s.enrollmentNumber ?? '').toLowerCase();
        if (!name.contains(q) && !email.contains(q) && !enroll.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  // ── Branch counts for the current semester (for chip badges) ──────────────

  Map<String, int> get _branchCounts {
    final counts = <String, int>{};
    for (final s in _allStudents) {
      final b = branchFromEnrollment(s.enrollmentNumber);
      if (b != null) counts[b] = (counts[b] ?? 0) + 1;
    }
    return counts;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final branchCounts = _branchCounts;

    return Scaffold(
      backgroundColor: AppTheme.bgDark,
      appBar: AppBarWithNotifications(title: 'Students'),
      body: Column(
        children: [
          // ── Search + filters ───────────────────────────────────────────────
          Container(
            color: AppTheme.surfaceDark,
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Search bar
                TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search by name, email, enrollment…',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                ),
                const SizedBox(height: 10),

                // ── Semester chips ─────────────────────────────────────────
                const _FilterLabel('Semester'),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _SemChip(
                        label: 'All',
                        selected: _semesterFilter == null,
                        onTap: () {
                          setState(() => _semesterFilter = null);
                          _load();
                        },
                      ),
                      ...List.generate(8, (i) => i + 1).map((s) => _SemChip(
                            label: 'Sem $s',
                            selected: _semesterFilter == s,
                            onTap: () {
                              setState(() => _semesterFilter = s);
                              _load();
                            },
                          )),
                    ],
                  ),
                ),
                const SizedBox(height: 10),

                // ── Branch chips ───────────────────────────────────────────
                const _FilterLabel('Branch'),
                const SizedBox(height: 6),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _BranchChip(
                        label: 'All',
                        count: _allStudents.length,
                        color: AppTheme.textSecondary,
                        selected: _branchFilter == null,
                        onTap: () => setState(() => _branchFilter = null),
                      ),
                      ..._kBranches.map((b) {
                        final count = branchCounts[b] ?? 0;
                        return _BranchChip(
                          label: b,
                          count: count,
                          color: _branchColor(b),
                          selected: _branchFilter == b,
                          onTap: () => setState(() =>
                              _branchFilter = _branchFilter == b ? null : b),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Count bar ──────────────────────────────────────────────────────
          if (!_loading && _error == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
              child: Row(children: [
                Text(
                  '${filtered.length} student${filtered.length == 1 ? '' : 's'}',
                  style:
                      const TextStyle(color: AppTheme.textMuted, fontSize: 13),
                ),
                if (_branchFilter != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color:
                          _branchColor(_branchFilter!).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _branchFilter!,
                      style: TextStyle(
                          color: _branchColor(_branchFilter!),
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
                if (_semesterFilter != null) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Sem $_semesterFilter',
                      style: const TextStyle(
                          color: AppTheme.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ]),
            ),

          // ── Student list ───────────────────────────────────────────────────
          Expanded(
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: LoadingShimmer(itemCount: 8, itemHeight: 72))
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
                          ]))
                    : filtered.isEmpty
                        ? Center(
                            child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                const Icon(Icons.people_outline,
                                    color: AppTheme.textMuted, size: 64),
                                const SizedBox(height: 16),
                                Text(
                                  _branchFilter != null
                                      ? 'No $_branchFilter students found'
                                      : 'No students found',
                                  style: const TextStyle(
                                      color: AppTheme.textSecondary),
                                ),
                              ]))
                        : RefreshIndicator(
                            onRefresh: _load,
                            color: AppTheme.primary,
                            backgroundColor: AppTheme.cardDark,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, i) => _StudentTile(
                                student: filtered[i],
                                onTap: () =>
                                    _showStudentDetail(context, filtered[i]),
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  void _showStudentDetail(BuildContext context, UserModel student) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.cardDark,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _StudentDetailSheet(student: student),
    );
  }
}

// ── Filter label ──────────────────────────────────────────────────────────────

class _FilterLabel extends StatelessWidget {
  final String text;
  const _FilterLabel(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(
            color: AppTheme.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5),
      );
}

// ── Semester chip ─────────────────────────────────────────────────────────────

class _SemChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _SemChip(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary : AppTheme.cardDark,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? AppTheme.primary : AppTheme.borderDark),
        ),
        child: Text(label,
            style: TextStyle(
                color: selected ? Colors.white : AppTheme.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500)),
      ),
    );
  }
}

// ── Branch chip ───────────────────────────────────────────────────────────────

class _BranchChip extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  const _BranchChip({
    required this.label,
    required this.count,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveColor = label == 'All' ? AppTheme.primary : color;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? effectiveColor.withValues(alpha: 0.18)
              : AppTheme.cardDark,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? effectiveColor : AppTheme.borderDark,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                  color: selected ? effectiveColor : AppTheme.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600),
            ),
            if (count > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? effectiveColor.withValues(alpha: 0.25)
                      : AppTheme.borderDark,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                      color: selected ? effectiveColor : AppTheme.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── Student tile ──────────────────────────────────────────────────────────────

class _StudentTile extends StatelessWidget {
  final UserModel student;
  final VoidCallback onTap;
  const _StudentTile({required this.student, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final branch = branchFromEnrollment(student.enrollmentNumber);
    final branchColor =
        branch != null ? _branchColor(branch) : AppTheme.textMuted;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppTheme.cardDark,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.borderDark),
        ),
        child: Row(
          children: [
            // Avatar with branch color accent
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: branchColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  student.name.isNotEmpty ? student.name[0].toUpperCase() : 'S',
                  style: TextStyle(
                      color: branchColor,
                      fontSize: 18,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(student.name,
                        style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(student.enrollmentNumber ?? student.email,
                        style: const TextStyle(
                            color: AppTheme.textMuted, fontSize: 12)),
                  ]),
            ),
            // Branch badge
            if (branch != null)
              Container(
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: branchColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: branchColor.withValues(alpha: 0.3)),
                ),
                child: Text(branch,
                    style: TextStyle(
                        color: branchColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w700)),
              ),
            // Semester badge
            if (student.semester != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('S${student.semester}',
                    style: const TextStyle(
                        color: AppTheme.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
              ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded,
                color: AppTheme.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}

// ── Student detail bottom sheet ───────────────────────────────────────────────

/// Groups raw [AttendanceModel] records into per-subject stats.
class _SubjectGroup {
  final String subject;
  final String classType;
  int total = 0;
  int present = 0;

  _SubjectGroup({required this.subject, required this.classType});

  int get absent => total - present;
  int get percentage => total == 0 ? 0 : ((present / total) * 100).round();
  bool get isBelowThreshold => percentage < 75;

  int get canMiss {
    final v = (present / 0.75 - total).floor();
    return v < 0 ? 0 : v;
  }

  int get mustAttend {
    final v = ((0.75 * total - present) / 0.25).ceil();
    return v < 0 ? 0 : v;
  }
}

class _StudentDetailSheet extends StatefulWidget {
  final UserModel student;
  const _StudentDetailSheet({required this.student});

  @override
  State<_StudentDetailSheet> createState() => _StudentDetailSheetState();
}

class _StudentDetailSheetState extends State<_StudentDetailSheet>
    with SingleTickerProviderStateMixin {
  final _attService = AttendanceService();
  late TabController _tabCtrl;

  AttendanceSummary? _summary;
  List<_SubjectGroup> _theoryGroups = [];
  List<_SubjectGroup> _labGroups = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _loadAttendance();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAttendance() async {
    try {
      final data = await _attService.getStudentAttendance(widget.student.id);
      final records = (data['records'] as List).cast<AttendanceModel>();
      final summary = data['summary'] as AttendanceSummary;

      final Map<String, _SubjectGroup> groups = {};
      for (final r in records) {
        if (r.type != 'class' || r.subject == null || r.subject!.isEmpty)
          continue;
        final key = '${r.subject}__${r.classType}';
        groups.putIfAbsent(key,
            () => _SubjectGroup(subject: r.subject!, classType: r.classType));
        groups[key]!.total++;
        if (r.status == 'present' || r.status == 'late') groups[key]!.present++;
      }

      final all = groups.values.toList()
        ..sort((a, b) => a.subject.compareTo(b.subject));

      setState(() {
        _summary = summary;
        _theoryGroups = all.where((g) => g.classType == 'theory').toList();
        _labGroups = all.where((g) => g.classType == 'practical').toList();
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.student;
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppTheme.borderDark,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 16),

          // Student header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Center(
                    child: Text(
                      s.name.isNotEmpty ? s.name[0].toUpperCase() : 'S',
                      style: const TextStyle(
                          color: AppTheme.primary,
                          fontSize: 22,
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
                                color: AppTheme.textPrimary,
                                fontSize: 17,
                                fontWeight: FontWeight.w700)),
                        Text(s.enrollmentNumber ?? s.email,
                            style: const TextStyle(
                                color: AppTheme.textMuted, fontSize: 12)),
                      ]),
                ),
                // Branch badge
                Builder(builder: (_) {
                  final branch = branchFromEnrollment(s.enrollmentNumber);
                  if (branch == null) return const SizedBox.shrink();
                  final bc = _branchColor(branch);
                  return Container(
                    margin: const EdgeInsets.only(right: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: bc.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: bc.withValues(alpha: 0.3)),
                    ),
                    child: Text(branch,
                        style: TextStyle(
                            color: bc,
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                  );
                }),
                if (s.semester != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('Sem ${s.semester}',
                        style: const TextStyle(
                            color: AppTheme.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Info row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                if (s.department != null) ...[
                  const Icon(Icons.business_outlined,
                      size: 13, color: AppTheme.textMuted),
                  const SizedBox(width: 4),
                  Text(s.department!,
                      style: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 12)),
                  const SizedBox(width: 14),
                ],
                const Icon(Icons.email_outlined,
                    size: 13, color: AppTheme.textMuted),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(s.email,
                      style: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 12),
                      overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Full report button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  context.push('/report/${widget.student.id}');
                },
                icon: const Icon(Icons.assessment_outlined, size: 18),
                label: const Text('View Full Attendance Report'),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Overall summary bar
          if (_summary != null) _OverallBar(summary: _summary!),

          // Tab bar
          Container(
            color: AppTheme.surfaceDark,
            child: TabBar(
              controller: _tabCtrl,
              indicatorColor: AppTheme.primary,
              labelColor: AppTheme.primary,
              unselectedLabelColor: AppTheme.textMuted,
              tabs: [
                Tab(
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                      const Icon(Icons.menu_book_rounded, size: 14),
                      const SizedBox(width: 5),
                      Text('Theory (${_theoryGroups.length})'),
                    ])),
                Tab(
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                      const Icon(Icons.science_rounded, size: 14),
                      const SizedBox(width: 5),
                      Text('Lab (${_labGroups.length})'),
                    ])),
              ],
            ),
          ),

          // Tab content
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: AppTheme.primary))
                : TabBarView(
                    controller: _tabCtrl,
                    children: [
                      _SubjectGroupList(groups: _theoryGroups, type: 'theory'),
                      _SubjectGroupList(groups: _labGroups, type: 'lab'),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Overall bar ───────────────────────────────────────────────────────────────

class _OverallBar extends StatelessWidget {
  final AttendanceSummary summary;
  const _OverallBar({required this.summary});

  @override
  Widget build(BuildContext context) {
    final pct = summary.percentage;
    final color = pct >= 75
        ? AppTheme.success
        : pct >= 60
            ? AppTheme.warning
            : AppTheme.error;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      color: AppTheme.bgDark,
      child: Row(
        children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$pct% overall attendance',
                  style: TextStyle(
                      color: color, fontSize: 15, fontWeight: FontWeight.w700)),
              Text(
                  '${summary.present} present · ${summary.absent} absent · ${summary.total} total',
                  style:
                      const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
            ]),
          ),
          SizedBox(
            width: 44,
            height: 44,
            child: Stack(fit: StackFit.expand, children: [
              CircularProgressIndicator(
                value: pct / 100,
                strokeWidth: 5,
                backgroundColor: color.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation(color),
              ),
              Center(
                  child: Text('$pct%',
                      style: TextStyle(
                          color: color,
                          fontSize: 10,
                          fontWeight: FontWeight.w700))),
            ]),
          ),
        ],
      ),
    );
  }
}

// ── Subject group list ────────────────────────────────────────────────────────

class _SubjectGroupList extends StatelessWidget {
  final List<_SubjectGroup> groups;
  final String type;
  const _SubjectGroupList({required this.groups, required this.type});

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(
              type == 'theory'
                  ? Icons.menu_book_outlined
                  : Icons.science_outlined,
              color: AppTheme.textMuted,
              size: 48),
          const SizedBox(height: 12),
          Text('No $type records yet',
              style: const TextStyle(color: AppTheme.textSecondary)),
        ]),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: groups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) => _SubjectGroupCard(group: groups[i]),
    );
  }
}

// ── Subject group card ────────────────────────────────────────────────────────

class _SubjectGroupCard extends StatelessWidget {
  final _SubjectGroup group;
  const _SubjectGroupCard({required this.group});

  @override
  Widget build(BuildContext context) {
    final isLab = group.classType == 'practical';
    final color = isLab ? AppTheme.secondary : AppTheme.primary;
    final pct = group.percentage;
    final barColor = pct >= 75
        ? AppTheme.success
        : pct >= 60
            ? AppTheme.warning
            : AppTheme.error;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: group.isBelowThreshold
              ? AppTheme.warning.withValues(alpha: 0.4)
              : AppTheme.borderDark,
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                  isLab ? Icons.science_rounded : Icons.menu_book_rounded,
                  color: color,
                  size: 17),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(group.subject,
                  style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
            ),
            if (group.isBelowThreshold)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.warning.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text('Low',
                    style: TextStyle(
                        color: AppTheme.warning,
                        fontSize: 10,
                        fontWeight: FontWeight.w700)),
              ),
            Text('$pct%',
                style: TextStyle(
                    color: barColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct / 100,
            backgroundColor: barColor.withValues(alpha: 0.12),
            valueColor: AlwaysStoppedAnimation(barColor),
            minHeight: 5,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _Chip('P: ${group.present}', AppTheme.success),
            const SizedBox(width: 6),
            _Chip('A: ${group.absent}', AppTheme.error),
            const SizedBox(width: 6),
            _Chip('T: ${group.total}', AppTheme.primary),
            const Spacer(),
            if (!group.isBelowThreshold && group.canMiss > 0)
              _HintText(
                  '${group.canMiss} miss${group.canMiss == 1 ? '' : 'es'} left',
                  AppTheme.success)
            else if (group.isBelowThreshold)
              _HintText('Need ${group.mustAttend} more', AppTheme.error),
          ],
        ),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color color;
  const _Chip(this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }
}

class _HintText extends StatelessWidget {
  final String text;
  final Color color;
  const _HintText(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style:
            TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w500));
  }
}
