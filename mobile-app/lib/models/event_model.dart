class EventModel {
  final String id;
  final String title;
  final String description;
  final String createdById;
  final String? createdByName;
  final DateTime date;
  final String venue;
  final List<String> participantIds;
  final String status;
  final bool attendanceMarked;
  final int? maxParticipants;
  final int durationDays;
  final String? assignedFacultyId;
  final String? assignedFacultyName;
  final DateTime? createdAt;

  const EventModel({
    required this.id,
    required this.title,
    required this.description,
    required this.createdById,
    this.createdByName,
    required this.date,
    required this.venue,
    required this.participantIds,
    required this.status,
    required this.attendanceMarked,
    this.maxParticipants,
    required this.durationDays,
    this.assignedFacultyId,
    this.assignedFacultyName,
    this.createdAt,
  });

  factory EventModel.fromJson(Map<String, dynamic> json) {
    // createdBy can be a populated object or a plain ObjectId string
    final createdBy = json['createdBy'];
    String createdById = '';
    String? createdByName;
    if (createdBy is Map) {
      createdById = createdBy['_id']?.toString() ?? '';
      createdByName = createdBy['name']?.toString();
    } else if (createdBy != null) {
      createdById = createdBy.toString();
    }

    // assignedFaculty
    final af = json['assignedFaculty'];
    String? afId;
    String? afName;
    if (af is Map) {
      afId = af['_id']?.toString();
      afName = af['name']?.toString();
    } else if (af != null && af.toString().isNotEmpty) {
      afId = af.toString();
    }

    // participants — can be list of strings or list of objects
    List<String> participantIds = [];
    final rawParts = json['participants'];
    if (rawParts is List) {
      participantIds = rawParts
          .map((p) {
            if (p is Map) return p['_id']?.toString() ?? '';
            return p?.toString() ?? '';
          })
          .where((s) => s.isNotEmpty)
          .toList();
    }

    return EventModel(
      id: json['_id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      createdById: createdById,
      createdByName: createdByName,
      date: _parseDate(json['date']),
      venue: json['venue']?.toString() ?? 'TBD',
      participantIds: participantIds,
      status: json['status']?.toString() ?? 'upcoming',
      attendanceMarked: json['attendanceMarked'] == true,
      maxParticipants: (json['maxParticipants'] as num?)?.toInt(),
      durationDays: (json['durationDays'] as num?)?.toInt() ?? 1,
      assignedFacultyId: afId,
      assignedFacultyName: afName,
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

  bool get isUpcoming => status == 'upcoming';
  bool get isOngoing => status == 'ongoing';
  bool get isCompleted => status == 'completed';
  bool get isCancelled => status == 'cancelled';
  bool get canRegister => status == 'upcoming' || status == 'ongoing';
}
