/// Models for Feature 1 — Attendance Issue Solver (the new RBAC-aware
/// CorrectionRequest flow, routed to the student's group coordinator).
///
/// Backend: /api/corrections
///   POST   /            (student)        raise a correction
///   GET    /mine         (student)        own requests + status
///   GET    /inbox        (faculty/coord)  assigned inbox
///   PATCH  /:id/approve  (reviewer)       approve → appends attendance + bumps summary
///   PATCH  /:id/reject   (reviewer)       reject + facultyNote
library;

/// A single attendance-correction request as returned by `/mine` or `/inbox`.
class CorrectionRequest {
  final String id;
  final String requestType; // daily | event
  final String? subjectId;
  final String? subjectName;
  final String? subjectCode;
  final String? component; // theory | lab (daily only)
  final DateTime? attendanceDate;
  final String? eventId;
  final int? day;
  final String reason;
  final String status; // pending | approved | rejected
  final String? facultyNote;
  final DateTime? reviewedAt;
  final DateTime createdAt;

  // Present on the inbox (faculty/coordinator) view — the requesting student.
  final String? studentId;
  final String? studentName;
  final String? studentEnrollment;

  const CorrectionRequest({
    required this.id,
    required this.requestType,
    this.subjectId,
    this.subjectName,
    this.subjectCode,
    this.component,
    this.attendanceDate,
    this.eventId,
    this.day,
    required this.reason,
    required this.status,
    this.facultyNote,
    this.reviewedAt,
    required this.createdAt,
    this.studentId,
    this.studentName,
    this.studentEnrollment,
  });

  bool get isDaily => requestType == 'daily';
  bool get isPending => status == 'pending';

  /// "OS · Theory" or "Hackathon (Day 2)" — a short human label.
  String get slotLabel {
    if (isDaily) {
      final subj = subjectName ?? 'Subject';
      final comp = (component ?? '').isEmpty
          ? ''
          : ' · ${component![0].toUpperCase()}${component!.substring(1)}';
      return '$subj$comp';
    }
    return day != null ? 'Event (Day $day)' : 'Event';
  }

  static DateTime? _date(dynamic v) =>
      v == null ? null : DateTime.tryParse(v.toString());

  factory CorrectionRequest.fromJson(Map<String, dynamic> json) {
    // subjectId may be a populated object {_id,name,code} or a bare id string.
    String? subjId, subjName, subjCode;
    final rawSubj = json['subjectId'];
    if (rawSubj is Map) {
      subjId = rawSubj['_id']?.toString();
      subjName = rawSubj['name']?.toString();
      subjCode = rawSubj['code']?.toString();
    } else if (rawSubj != null) {
      subjId = rawSubj.toString();
    }

    // studentId may be populated {_id,name,enrollmentNumber} on the inbox view.
    String? studId, studName, studEnroll;
    final rawStud = json['studentId'];
    if (rawStud is Map) {
      studId = rawStud['_id']?.toString();
      studName = rawStud['name']?.toString();
      studEnroll = rawStud['enrollmentNumber']?.toString();
    } else if (rawStud != null) {
      studId = rawStud.toString();
    }

    final rawEvent = json['eventId'];
    String? eventId;
    if (rawEvent is Map) {
      eventId = rawEvent['_id']?.toString();
    } else if (rawEvent != null) {
      eventId = rawEvent.toString();
    }

    return CorrectionRequest(
      id: json['_id']?.toString() ?? '',
      requestType: json['requestType']?.toString() ?? 'daily',
      subjectId: subjId,
      subjectName: subjName,
      subjectCode: subjCode,
      component: json['component']?.toString(),
      attendanceDate: _date(json['attendanceDate']),
      eventId: eventId,
      day: (json['day'] as num?)?.toInt(),
      reason: json['reason']?.toString() ?? '',
      status: json['status']?.toString() ?? 'pending',
      facultyNote: json['facultyNote']?.toString(),
      reviewedAt: _date(json['reviewedAt']),
      createdAt: _date(json['createdAt']) ?? DateTime.now(),
      studentId: studId,
      studentName: studName,
      studentEnrollment: studEnroll,
    );
  }
}

/// A pickable subject+component option for the "raise correction" form,
/// sourced from the threshold tracker (`/insights/threshold/:id`).
class CorrectionSubjectOption {
  final String subjectId;
  final String subject;
  final String component; // theory | lab
  final int pct;

  const CorrectionSubjectOption({
    required this.subjectId,
    required this.subject,
    required this.component,
    required this.pct,
  });

  String get label {
    final comp =
        component.isEmpty ? '' : ' · ${component[0].toUpperCase()}${component.substring(1)}';
    return '$subject$comp';
  }

  factory CorrectionSubjectOption.fromThresholdJson(Map<String, dynamic> j) {
    return CorrectionSubjectOption(
      subjectId: j['subjectId']?.toString() ?? '',
      subject: j['subject']?.toString() ?? 'Subject',
      component: j['component']?.toString() ?? 'theory',
      pct: (j['pct'] as num?)?.toInt() ?? 0,
    );
  }
}
