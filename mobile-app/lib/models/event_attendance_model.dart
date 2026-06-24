class EventAttendanceModel {
  final String id;
  final String studentId;
  final String eventId;
  final int day;
  final String status;
  final String markedById;
  final String source;
  final String? verificationRequestId;
  final DateTime? createdAt;

  const EventAttendanceModel({
    required this.id,
    required this.studentId,
    required this.eventId,
    required this.day,
    required this.status,
    required this.markedById,
    required this.source,
    this.verificationRequestId,
    this.createdAt,
  });

  factory EventAttendanceModel.fromJson(Map<String, dynamic> json) {
    final student = json['student'];
    final event = json['event'];
    final markedBy = json['markedBy'];

    String studentId = '';
    if (student is Map) {
      studentId = student['_id']?.toString() ?? '';
    } else if (student != null) {
      studentId = student.toString();
    }

    String eventId = '';
    if (event is Map) {
      eventId = event['_id']?.toString() ?? '';
    } else if (event != null) {
      eventId = event.toString();
    }

    String markedById = '';
    if (markedBy is Map) {
      markedById = markedBy['_id']?.toString() ?? '';
    } else if (markedBy != null) {
      markedById = markedBy.toString();
    }

    return EventAttendanceModel(
      id: json['_id']?.toString() ?? '',
      studentId: studentId,
      eventId: eventId,
      day: (json['day'] as num?)?.toInt() ?? 1,
      status: json['status']?.toString() ?? 'absent',
      markedById: markedById,
      source: json['source']?.toString() ?? 'manual',
      verificationRequestId: json['verificationRequest']?.toString(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }
}

class VerificationRequestModel {
  final String id;
  final String studentId;
  final String? studentName;
  final String? studentEnrollment;
  final String eventId;
  final String? eventTitle;
  final int day;
  final String reason;
  final String status;
  final String? reviewedById;
  final DateTime? reviewedAt;
  final String facultyNote;
  final DateTime? createdAt;

  const VerificationRequestModel({
    required this.id,
    required this.studentId,
    this.studentName,
    this.studentEnrollment,
    required this.eventId,
    this.eventTitle,
    required this.day,
    required this.reason,
    required this.status,
    this.reviewedById,
    this.reviewedAt,
    required this.facultyNote,
    this.createdAt,
  });

  factory VerificationRequestModel.fromJson(Map<String, dynamic> json) {
    final student = json['student'];
    final event = json['event'];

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

    String eventId = '';
    String? eventTitle;
    if (event is Map) {
      eventId = event['_id']?.toString() ?? '';
      eventTitle = event['title']?.toString();
    } else if (event != null) {
      eventId = event.toString();
    }

    final reviewedBy = json['reviewedBy'];
    String? reviewedById;
    if (reviewedBy is Map) {
      reviewedById = reviewedBy['_id']?.toString();
    } else if (reviewedBy != null) {
      reviewedById = reviewedBy.toString();
    }

    return VerificationRequestModel(
      id: json['_id']?.toString() ?? '',
      studentId: studentId,
      studentName: studentName,
      studentEnrollment: studentEnrollment,
      eventId: eventId,
      eventTitle: eventTitle,
      day: (json['day'] as num?)?.toInt() ?? 1,
      reason: json['reason']?.toString() ?? '',
      status: json['status']?.toString() ?? 'pending',
      reviewedById: reviewedById,
      reviewedAt: json['reviewedAt'] != null
          ? DateTime.tryParse(json['reviewedAt'].toString())
          : null,
      facultyNote: json['facultyNote']?.toString() ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }

  bool get isPending => status == 'pending';
  bool get isApproved => status == 'approved';
  bool get isRejected => status == 'rejected';
}
