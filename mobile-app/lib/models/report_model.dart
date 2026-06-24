/// Consolidated student attendance report (GET /reports/student/...).
class StudentReport {
  final DateTime generatedAt;
  final ReportStudent student;
  final ReportClassSection classSection;
  final ReportActivitySection activity;
  final ReportStat overall;
  final ReportAnomaly anomaly;
  final List<ReportSubject> atRiskSubjects;
  final ReportIssues issues;

  const StudentReport({
    required this.generatedAt,
    required this.student,
    required this.classSection,
    required this.activity,
    required this.overall,
    required this.anomaly,
    required this.atRiskSubjects,
    required this.issues,
  });

  factory StudentReport.fromJson(Map<String, dynamic> json) {
    final cls = json['class'] as Map<String, dynamic>? ?? {};
    List<ReportSubject> subs(dynamic raw) => (raw is List)
        ? raw
            .map((e) => ReportSubject.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : <ReportSubject>[];

    return StudentReport(
      generatedAt: DateTime.tryParse(json['generatedAt']?.toString() ?? '') ??
          DateTime.now(),
      student: ReportStudent.fromJson(
          Map<String, dynamic>.from(json['student'] as Map? ?? {})),
      classSection: ReportClassSection(
        theory: subs(cls['theory']),
        practical: subs(cls['practical']),
        overallTheory: ReportStat.fromJson(
            Map<String, dynamic>.from(cls['overallTheory'] as Map? ?? {})),
        overallPractical: ReportStat.fromJson(
            Map<String, dynamic>.from(cls['overallPractical'] as Map? ?? {})),
        overall: ReportStat.fromJson(
            Map<String, dynamic>.from(cls['overall'] as Map? ?? {})),
      ),
      activity: ReportActivitySection.fromJson(
          Map<String, dynamic>.from(json['activity'] as Map? ?? {})),
      overall: ReportStat.fromJson(
          Map<String, dynamic>.from(json['overall'] as Map? ?? {})),
      anomaly: ReportAnomaly.fromJson(
          Map<String, dynamic>.from(json['anomaly'] as Map? ?? {})),
      atRiskSubjects: subs(json['atRiskSubjects']),
      issues: ReportIssues.fromJson(
          Map<String, dynamic>.from(json['issues'] as Map? ?? {})),
    );
  }
}

class ReportStudent {
  final String name;
  final String? enrollmentNumber;
  final int? semester;
  final String? branch;
  final String? department;
  final String? email;

  const ReportStudent({
    required this.name,
    this.enrollmentNumber,
    this.semester,
    this.branch,
    this.department,
    this.email,
  });

  factory ReportStudent.fromJson(Map<String, dynamic> json) => ReportStudent(
        name: json['name']?.toString() ?? 'Student',
        enrollmentNumber: json['enrollmentNumber']?.toString(),
        semester: (json['semester'] as num?)?.toInt(),
        branch: json['branch']?.toString(),
        department: json['department']?.toString(),
        email: json['email']?.toString(),
      );
}

class ReportStat {
  final int total;
  final int present;
  final int percentage;

  const ReportStat(
      {required this.total, required this.present, required this.percentage});

  factory ReportStat.fromJson(Map<String, dynamic> json) => ReportStat(
        total: (json['total'] as num?)?.toInt() ??
            (json['totalDays'] as num?)?.toInt() ??
            0,
        present: (json['present'] as num?)?.toInt() ??
            (json['presentDays'] as num?)?.toInt() ??
            0,
        percentage: (json['percentage'] as num?)?.toInt() ?? 0,
      );
}

class ReportClassSection {
  final List<ReportSubject> theory;
  final List<ReportSubject> practical;
  final ReportStat overallTheory;
  final ReportStat overallPractical;
  final ReportStat overall;

  const ReportClassSection({
    required this.theory,
    required this.practical,
    required this.overallTheory,
    required this.overallPractical,
    required this.overall,
  });
}

class ReportSubject {
  final String subject;
  final String classType;
  final int total;
  final int present;
  final int absent;
  final int late;
  final int percentage;
  final int canMiss;
  final int mustAttend;
  final String riskLevel; // safe | caution | warning | critical

  const ReportSubject({
    required this.subject,
    required this.classType,
    required this.total,
    required this.present,
    required this.absent,
    required this.late,
    required this.percentage,
    required this.canMiss,
    required this.mustAttend,
    required this.riskLevel,
  });

  factory ReportSubject.fromJson(Map<String, dynamic> json) => ReportSubject(
        subject: json['subject']?.toString() ?? '',
        classType: json['classType']?.toString() ?? 'theory',
        total: (json['total'] as num?)?.toInt() ?? 0,
        present: (json['present'] as num?)?.toInt() ?? 0,
        absent: (json['absent'] as num?)?.toInt() ?? 0,
        late: (json['late'] as num?)?.toInt() ?? 0,
        percentage: (json['percentage'] as num?)?.toInt() ?? 0,
        canMiss: (json['canMiss'] as num?)?.toInt() ?? 0,
        mustAttend: (json['mustAttend'] as num?)?.toInt() ?? 0,
        riskLevel: json['riskLevel']?.toString() ?? 'safe',
      );
}

class ReportActivitySection {
  final List<ReportEvent> events;
  final int eventsParticipated;
  final int eventsAttended;
  final ReportStat overall;

  const ReportActivitySection({
    required this.events,
    required this.eventsParticipated,
    required this.eventsAttended,
    required this.overall,
  });

  factory ReportActivitySection.fromJson(Map<String, dynamic> json) =>
      ReportActivitySection(
        events: (json['events'] is List)
            ? (json['events'] as List)
                .map((e) => ReportEvent.fromJson(Map<String, dynamic>.from(e)))
                .toList()
            : [],
        eventsParticipated: (json['eventsParticipated'] as num?)?.toInt() ?? 0,
        eventsAttended: (json['eventsAttended'] as num?)?.toInt() ?? 0,
        overall: ReportStat.fromJson(
            Map<String, dynamic>.from(json['overall'] as Map? ?? {})),
      );
}

class ReportEvent {
  final String title;
  final DateTime? date;
  final int durationDays;
  final int present;
  final int percentage;

  const ReportEvent({
    required this.title,
    this.date,
    required this.durationDays,
    required this.present,
    required this.percentage,
  });

  factory ReportEvent.fromJson(Map<String, dynamic> json) => ReportEvent(
        title: json['title']?.toString() ?? 'Event',
        date: json['date'] != null
            ? DateTime.tryParse(json['date'].toString())
            : null,
        durationDays: (json['durationDays'] as num?)?.toInt() ?? 1,
        present: (json['present'] as num?)?.toInt() ?? 0,
        percentage: (json['percentage'] as num?)?.toInt() ?? 0,
      );
}

class ReportAnomaly {
  final bool isAnomaly;
  final int classPct;
  final int activityPct;
  final String? explanation;

  const ReportAnomaly({
    required this.isAnomaly,
    required this.classPct,
    required this.activityPct,
    this.explanation,
  });

  factory ReportAnomaly.fromJson(Map<String, dynamic> json) => ReportAnomaly(
        isAnomaly: json['isAnomaly'] == true,
        classPct: (json['classPct'] as num?)?.toInt() ?? 0,
        activityPct: (json['activityPct'] as num?)?.toInt() ?? 0,
        explanation: json['explanation']?.toString(),
      );
}

class ReportIssues {
  final int pending;
  final int approved;
  final int rejected;
  final int total;
  final List<ReportIssueItem> items;

  const ReportIssues({
    required this.pending,
    required this.approved,
    required this.rejected,
    required this.total,
    required this.items,
  });

  factory ReportIssues.fromJson(Map<String, dynamic> json) {
    final summary = Map<String, dynamic>.from(json['summary'] as Map? ?? {});
    return ReportIssues(
      pending: (summary['pending'] as num?)?.toInt() ?? 0,
      approved: (summary['approved'] as num?)?.toInt() ?? 0,
      rejected: (summary['rejected'] as num?)?.toInt() ?? 0,
      total: (summary['total'] as num?)?.toInt() ?? 0,
      items: (json['items'] is List)
          ? (json['items'] as List)
              .map((e) =>
                  ReportIssueItem.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : [],
    );
  }
}

class ReportIssueItem {
  final String kind; // class | event
  final String subject;
  final String? classType;
  final DateTime? date;
  final int? day;
  final String reason;
  final String status;
  final String facultyNote;

  const ReportIssueItem({
    required this.kind,
    required this.subject,
    this.classType,
    this.date,
    this.day,
    required this.reason,
    required this.status,
    required this.facultyNote,
  });

  factory ReportIssueItem.fromJson(Map<String, dynamic> json) =>
      ReportIssueItem(
        kind: json['kind']?.toString() ?? 'class',
        subject: json['subject']?.toString() ?? '',
        classType: json['classType']?.toString(),
        date: json['date'] != null
            ? DateTime.tryParse(json['date'].toString())
            : null,
        day: (json['day'] as num?)?.toInt(),
        reason: json['reason']?.toString() ?? '',
        status: json['status']?.toString() ?? 'pending',
        facultyNote: json['facultyNote']?.toString() ?? '',
      );
}
