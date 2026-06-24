import 'package:flutter/foundation.dart' show kIsWeb;

class AppConstants {
  /// On web (flutter run -d chrome) the backend is on the same machine.
  /// On Android emulator use 10.0.2.2 (maps to host loopback).
  /// On a physical device replace with your LAN IP, e.g. 192.168.1.x
  static String get baseUrl =>
      kIsWeb ? 'http://localhost:5000/api' : 'http://10.0.2.2:5000/api';

  static String get socketUrl =>
      kIsWeb ? 'http://localhost:5000' : 'http://10.0.2.2:5000';

  // Storage keys
  static const String tokenKey = 'saisa_token';
  static const String userKey = 'saisa_user';

  // Roles
  static const String roleStudent = 'student';
  static const String roleFaculty = 'eventfaculty';
  static const String roleCoordinator = 'coordinator';

  // Pagination
  static const int defaultPageSize = 20;
}
