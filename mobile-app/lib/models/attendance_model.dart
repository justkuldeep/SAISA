class AttendanceModel {
  final String id;
  final String studentId;
  final String markedById;
  final String type; // class | event
  final String? eventId;
  final String? eventTitle;
  final String? subject;
  final String classType; // theory | practical
  final DateTime date;
  final String status; // present | absent | late
  final int? semester;
  final String remarks;
  final bool verified;
  final DateTime? createdAt;

  const AttendanceModel({
    required this.id,
    required this.studentId,
    required this.markedById,
    required this.type,
    this.eventId,
    this.eventTitle,
    this.subject,
    required this.classType,
    required this.date,
    required this.status,
    this.semester,
    required this.remarks,
    required this.verified,
    this.createdAt,
  });

  factory AttendanceModel.fromJson(Map<String, dynamic> json) {
    // student field can be an ObjectId string or a populated object
    final student = json['student'];
    final markedBy = json['markedBy'];
    final event = json['event'];

    String studentId = '';
    if (student is Map) {
      studentId = student['_id']?.toString() ?? '';
    } else if (student != null) {
      studentId = student.toString();
    }

    String markedById = '';
    if (markedBy is Map) {
      markedById = markedBy['_id']?.toString() ?? '';
    } else if (markedBy != null) {
      markedById = markedBy.toString();
    }

    String? eventId;
    String? eventTitle;
    if (event is Map) {
      eventId = event['_id']?.toString();
      eventTitle = event['title']?.toString();
    } else if (event != null) {
      eventId = event.toString();
    }

    return AttendanceModel(
      id: json['_id']?.toString() ?? '',
      studentId: studentId,
      markedById: markedById,
      type: json['type']?.toString() ?? 'class',
      eventId: eventId,
      eventTitle: eventTitle,
      subject: json['subject']?.toString(),
      classType: json['classType']?.toString() ?? 'theory',
      date: _parseDate(json['date']),
      status: json['status']?.toString() ?? 'present',
      semester: (json['semester'] as num?)?.toInt(),
      remarks: json['remarks']?.toString() ?? '',
      verified: json['verified'] == true,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }

  static DateTime _parseDate(dynamic val) {
    if (val == null) return DateTime.now();
    try {
      return DateTime.parse(val.toString());
    } catch (_) {
      return DateTime.now();
    }
  }

  bool get isPresent => status == 'present' || status == 'late';

  /// Display label: subject name or event title or type
  String get displayLabel {
    if (subject != null && subject!.isNotEmpty) return subject!;
    if (eventTitle != null && eventTitle!.isNotEmpty) return eventTitle!;
    return type.toUpperCase();
  }
}

// ── Summary returned by GET /attendance/my ────────────────────────────────────

class AttendanceSummary {
  final int total;
  final int present;
  final int absent;
  final int late;
  final int percentage;

  const AttendanceSummary({
    required this.total,
    required this.present,
    required this.absent,
    required this.late,
    required this.percentage,
  });

  factory AttendanceSummary.fromJson(Map<String, dynamic> json) {
    final total = (json['total'] as num?)?.toInt() ?? 0;
    final present = (json['present'] as num?)?.toInt() ?? 0;
    final absent = (json['absent'] as num?)?.toInt() ?? 0;
    final late = (json['late'] as num?)?.toInt() ?? 0;
    final pct = (json['percentage'] as num?)?.toInt() ?? 0;

    return AttendanceSummary(
      total: total,
      present: present,
      absent: absent,
      late: late,
      percentage: pct,
    );
  }

  factory AttendanceSummary.empty() => const AttendanceSummary(
      total: 0, present: 0, absent: 0, late: 0, percentage: 0);
}

// ── Dashboard summary returned by GET /attendance/dashboard-summary ───────────

class DashboardSummary {
  final AttendanceStat theory;
  final AttendanceStat practical;
  final AttendanceStat activity;
  final AttendanceStat overall;
  final AttendanceStat classOverall;

  const DashboardSummary({
    required this.theory,
    required this.practical,
    required this.activity,
    required this.overall,
    required this.classOverall,
  });

  factory DashboardSummary.fromJson(Map<String, dynamic> json) {
    return DashboardSummary(
      theory: AttendanceStat.fromJson(
          json['theory'] as Map<String, dynamic>? ?? {}),
      practical: AttendanceStat.fromJson(
          json['practical'] as Map<String, dynamic>? ?? {}),
      activity: AttendanceStat.fromJson(
          json['activity'] as Map<String, dynamic>? ?? {}),
      overall: AttendanceStat.fromJson(
          json['overall'] as Map<String, dynamic>? ?? {}),
      classOverall: AttendanceStat.fromJson(
          json['classOverall'] as Map<String, dynamic>? ?? {}),
    );
  }

  factory DashboardSummary.empty() => DashboardSummary(
        theory: AttendanceStat.empty(),
        practical: AttendanceStat.empty(),
        activity: AttendanceStat.empty(),
        overall: AttendanceStat.empty(),
        classOverall: AttendanceStat.empty(),
      );
}

class AttendanceStat {
  final int total;
  final int present;
  final int percentage;

  const AttendanceStat({
    required this.total,
    required this.present,
    required this.percentage,
  });

  factory AttendanceStat.fromJson(Map<String, dynamic> json) {
    return AttendanceStat(
      total: (json['total'] as num?)?.toInt() ?? 0,
      present: (json['present'] as num?)?.toInt() ?? 0,
      percentage: (json['percentage'] as num?)?.toInt() ?? 0,
    );
  }

  factory AttendanceStat.empty() =>
      const AttendanceStat(total: 0, present: 0, percentage: 0);
}

// ── Subject-wise attendance (GET /attendance/my/subjects) ─────────────────────

class SubjectAttendanceData {
  final int? semester;
  final List<SubjectStat> theory;
  final List<SubjectStat> practical;
  final AttendanceStat overallTheory;
  final AttendanceStat overallPractical;
  final AttendanceStat overall;

  const SubjectAttendanceData({
    this.semester,
    required this.theory,
    required this.practical,
    required this.overallTheory,
    required this.overallPractical,
    required this.overall,
  });

  factory SubjectAttendanceData.fromJson(Map<String, dynamic> json) {
    List<SubjectStat> _parseList(dynamic raw) {
      if (raw is! List) return [];
      return raw
          .map((e) => SubjectStat.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return SubjectAttendanceData(
      semester: (json['semester'] as num?)?.toInt(),
      theory: _parseList(json['theory']),
      practical: _parseList(json['practical']),
      overallTheory: AttendanceStat.fromJson(
          json['overallTheory'] as Map<String, dynamic>? ?? {}),
      overallPractical: AttendanceStat.fromJson(
          json['overallPractical'] as Map<String, dynamic>? ?? {}),
      overall: AttendanceStat.fromJson(
          json['overall'] as Map<String, dynamic>? ?? {}),
    );
  }

  factory SubjectAttendanceData.empty() => SubjectAttendanceData(
        theory: [],
        practical: [],
        overallTheory: AttendanceStat.empty(),
        overallPractical: AttendanceStat.empty(),
        overall: AttendanceStat.empty(),
      );
}

class SubjectStat {
  final String subject;
  final String classType; // theory | practical
  final int total;
  final int present;
  final int absent;
  final int late;
  final int percentage;
  final List<SubjectRecord> records;

  const SubjectStat({
    required this.subject,
    required this.classType,
    required this.total,
    required this.present,
    required this.absent,
    required this.late,
    required this.percentage,
    required this.records,
  });

  factory SubjectStat.fromJson(Map<String, dynamic> json) {
    final rawRecs = json['records'] as List? ?? [];
    return SubjectStat(
      subject: json['subject']?.toString() ?? '',
      classType: json['classType']?.toString() ?? 'theory',
      total: (json['total'] as num?)?.toInt() ?? 0,
      present: (json['present'] as num?)?.toInt() ?? 0,
      absent: (json['absent'] as num?)?.toInt() ?? 0,
      late: (json['late'] as num?)?.toInt() ?? 0,
      percentage: (json['percentage'] as num?)?.toInt() ?? 0,
      records: rawRecs
          .map((r) => SubjectRecord.fromJson(Map<String, dynamic>.from(r)))
          .toList(),
    );
  }

  bool get isBelowThreshold => percentage < 75;
}

class SubjectRecord {
  final String id;
  final DateTime date;
  final String status;
  final bool verified;
  final String remarks;

  /// Status of the student's attendance-issue request for this record, if any:
  /// null | 'pending' | 'approved' | 'rejected'
  final String? verificationStatus;

  const SubjectRecord({
    required this.id,
    required this.date,
    required this.status,
    required this.verified,
    required this.remarks,
    this.verificationStatus,
  });

  factory SubjectRecord.fromJson(Map<String, dynamic> json) {
    return SubjectRecord(
      id: json['_id']?.toString() ?? '',
      date: json['date'] != null
          ? DateTime.tryParse(json['date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      status: json['status']?.toString() ?? 'present',
      verified: json['verified'] == true,
      remarks: json['remarks']?.toString() ?? '',
      verificationStatus: json['verificationStatus']?.toString(),
    );
  }

  bool get hasPendingRequest => verificationStatus == 'pending';
  bool get canRequest =>
      (status == 'absent') &&
      !verified &&
      (verificationStatus == null || verificationStatus == 'rejected');
}

// ── Class attendance verification request (issue solver) ──────────────────────

class ClassVerificationRequestModel {
  final String id;
  final String studentId;
  final String? studentName;
  final String? studentEnrollment;
  final String subject;
  final String classType;
  final int? semester;
  final DateTime? attendanceDate;
  final String reason;
  final String status;
  final String facultyNote;
  final DateTime? createdAt;
  final DateTime? reviewedAt;

  const ClassVerificationRequestModel({
    required this.id,
    required this.studentId,
    this.studentName,
    this.studentEnrollment,
    required this.subject,
    required this.classType,
    this.semester,
    this.attendanceDate,
    required this.reason,
    required this.status,
    required this.facultyNote,
    this.createdAt,
    this.reviewedAt,
  });

  factory ClassVerificationRequestModel.fromJson(Map<String, dynamic> json) {
    final student = json['student'];
    String studentId = '';
    String? studentName;
    String? studentEnrollment;
    if (student is Map) {
      studentId = student['_id']?.toString() ?? '';
      studentName = student['name']?.toString();
      studentEnrollment = student['enrollmentNumber']?.toString();
    } else if (student != null) {
      studentId = student.toString();
    }

    return ClassVerificationRequestModel(
      id: json['_id']?.toString() ?? '',
      studentId: studentId,
      studentName: studentName,
      studentEnrollment: studentEnrollment,
      subject: json['subject']?.toString() ?? '',
      classType: json['classType']?.toString() ?? 'theory',
      semester: (json['semester'] as num?)?.toInt(),
      attendanceDate: json['attendanceDate'] != null
          ? DateTime.tryParse(json['attendanceDate'].toString())
          : null,
      reason: json['reason']?.toString() ?? '',
      status: json['status']?.toString() ?? 'pending',
      facultyNote: json['facultyNote']?.toString() ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
      reviewedAt: json['reviewedAt'] != null
          ? DateTime.tryParse(json['reviewedAt'].toString())
          : null,
    );
  }

  bool get isPending => status == 'pending';
}
