import 'dart:convert';

class UserModel {
  final String id;
  final String name;
  final String email;
  final String role;
  final String? enrollmentNumber;
  final String? department;
  final int? semester;
  final bool isActive;
  final String profileImage;
  final DateTime? createdAt;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.enrollmentNumber,
    this.department,
    this.semester,
    required this.isActive,
    required this.profileImage,
    this.createdAt,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      role: json['role']?.toString() ?? 'student',
      enrollmentNumber: json['enrollmentNumber']?.toString(),
      department: json['department']?.toString(),
      semester: (json['semester'] as num?)?.toInt(),
      isActive: json['isActive'] != false, // default true
      profileImage: json['profileImage']?.toString() ?? '',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        '_id': id,
        'name': name,
        'email': email,
        'role': role,
        'enrollmentNumber': enrollmentNumber,
        'department': department,
        'semester': semester,
        'isActive': isActive,
        'profileImage': profileImage,
      };

  String toJsonString() => jsonEncode(toJson());

  bool get isStudent => role == 'student';
  bool get isFaculty => role == 'eventfaculty';

  /// eventfaculty also acts as class coordinator — they have both roles
  bool get isCoordinator => role == 'coordinator' || role == 'eventfaculty';
  bool get isPureFaculty => role == 'eventfaculty';
  bool get isPureCoordinator => role == 'coordinator';

  String get roleLabel {
    switch (role) {
      case 'student':
        return 'Student';
      case 'eventfaculty':
        return 'Event Faculty & Coordinator';
      case 'coordinator':
        return 'Class Coordinator';
      default:
        return role;
    }
  }

  /// First letter of name, safe
  String get initial => name.isNotEmpty ? name[0].toUpperCase() : '?';

  UserModel copyWith({
    String? name,
    String? department,
    int? semester,
    String? profileImage,
  }) {
    return UserModel(
      id: id,
      name: name ?? this.name,
      email: email,
      role: role,
      enrollmentNumber: enrollmentNumber,
      department: department ?? this.department,
      semester: semester ?? this.semester,
      isActive: isActive,
      profileImage: profileImage ?? this.profileImage,
      createdAt: createdAt,
    );
  }
}
