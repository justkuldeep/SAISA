import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/attendance_model.dart';

class AttendanceService {
  final _api = ApiClient();

  /// GET /attendance/dashboard-summary
  Future<DashboardSummary> getDashboardSummary() async {
    try {
      final res = await _api.get('/attendance/dashboard-summary');
      final data = res.data['data'];
      if (data == null) return DashboardSummary.empty();
      return DashboardSummary.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load dashboard: $e');
    }
  }

  /// GET /attendance/my
  Future<Map<String, dynamic>> getMyAttendance({
    String? type,
    String? from,
    String? to,
    int page = 1,
    int limit = 100,
  }) async {
    try {
      final res = await _api.get('/attendance/my', queryParams: {
        if (type != null && type.isNotEmpty) 'type': type,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        'page': page,
        'limit': limit,
      });

      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      final rawRecords = data['records'] as List? ?? [];
      final rawSummary = data['summary'] as Map<String, dynamic>? ?? {};

      return {
        'records': rawRecords
            .map((r) => AttendanceModel.fromJson(Map<String, dynamic>.from(r)))
            .toList(),
        'summary': AttendanceSummary.fromJson(rawSummary),
        'pagination': data['pagination'],
      };
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load attendance: $e');
    }
  }

  /// GET /attendance/student/:id
  Future<Map<String, dynamic>> getStudentAttendance(
    String studentId, {
    String? type,
    String? from,
    String? to,
  }) async {
    try {
      final res = await _api.get(
        '/attendance/student/$studentId',
        queryParams: {
          if (type != null) 'type': type,
          if (from != null) 'from': from,
          if (to != null) 'to': to,
        },
      );
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      final rawRecords = data['records'] as List? ?? [];
      final rawSummary = data['summary'] as Map<String, dynamic>? ?? {};

      return {
        'student': data['student'],
        'records': rawRecords
            .map((r) => AttendanceModel.fromJson(Map<String, dynamic>.from(r)))
            .toList(),
        'summary': AttendanceSummary.fromJson(rawSummary),
      };
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load student attendance: $e');
    }
  }

  /// POST /attendance/mark
  Future<AttendanceModel> markAttendance({
    required String studentId,
    required String type,
    String? subject,
    String? date,
    String status = 'present',
    String? eventId,
    int? semester,
    String? remarks,
  }) async {
    try {
      final res = await _api.post('/attendance/mark', data: {
        'studentId': studentId,
        'type': type,
        if (subject != null) 'subject': subject,
        if (date != null) 'date': date,
        'status': status,
        if (eventId != null) 'eventId': eventId,
        if (semester != null) 'semester': semester,
        if (remarks != null) 'remarks': remarks,
      });
      return AttendanceModel.fromJson(
          Map<String, dynamic>.from(res.data['data']['attendance']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// POST /attendance/bulk
  Future<Map<String, dynamic>> bulkMarkAttendance({
    required List<Map<String, dynamic>> records,
    required String type,
    required String subject,
    String? date,
    int? semester,
  }) async {
    try {
      final res = await _api.post('/attendance/bulk', data: {
        'records': records,
        'type': type,
        'subject': subject,
        if (date != null) 'date': date,
        if (semester != null) 'semester': semester,
      });
      return res.data['data'] as Map<String, dynamic>? ?? {};
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// PUT /attendance/verify-batch
  Future<void> verifyBatch(List<String> attendanceIds) async {
    try {
      await _api.put('/attendance/verify-batch',
          data: {'attendanceIds': attendanceIds});
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// GET /attendance/my/subjects  — subject-wise hierarchy for student
  Future<SubjectAttendanceData> getMySubjectAttendance() async {
    try {
      final res = await _api.get('/attendance/my/subjects');
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      return SubjectAttendanceData.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load subject attendance: $e');
    }
  }

  Future<Map<String, dynamic>> getClassAttendanceSummary({
    String? date,
    String? subject,
    int? semester,
  }) async {
    try {
      final res = await _api.get('/attendance/summary', queryParams: {
        if (date != null) 'date': date,
        if (subject != null) 'subject': subject,
        if (semester != null) 'semester': semester,
      });
      return res.data['data'] as Map<String, dynamic>? ?? {};
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  // ── Class attendance issue solver ────────────────────────────────────────

  /// POST /attendance/class-verify-request  (student)
  Future<ClassVerificationRequestModel> submitClassVerificationRequest({
    required String subject,
    required String classType,
    required String date,
    String reason = '',
  }) async {
    try {
      final res = await _api.post('/attendance/class-verify-request', data: {
        'subject': subject,
        'classType': classType,
        'date': date,
        'reason': reason,
      });
      return ClassVerificationRequestModel.fromJson(
          Map<String, dynamic>.from(res.data['data']['request']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// GET /attendance/class-verification-requests  (faculty)
  Future<List<ClassVerificationRequestModel>> getClassVerificationRequests({
    String status = 'pending',
  }) async {
    try {
      final res = await _api.get(
        '/attendance/class-verification-requests',
        queryParams: {'status': status},
      );
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      final raw = data['requests'] as List? ?? [];
      return raw
          .map((r) =>
              ClassVerificationRequestModel.fromJson(Map<String, dynamic>.from(r)))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load class requests: $e');
    }
  }

  /// PUT /attendance/class-verification-requests/:id/approve  (faculty)
  Future<void> approveClassRequest(String id, {String facultyNote = ''}) async {
    try {
      await _api.put(
        '/attendance/class-verification-requests/$id/approve',
        data: {'facultyNote': facultyNote},
      );
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// PUT /attendance/class-verification-requests/:id/reject  (faculty)
  Future<void> rejectClassRequest(String id, {String facultyNote = ''}) async {
    try {
      await _api.put(
        '/attendance/class-verification-requests/$id/reject',
        data: {'facultyNote': facultyNote},
      );
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  // ── Lecture attendance (faculty) ─────────────────────────────────────────

  /// GET /lecture/students?semester=6&branch=AIML
  Future<List<Map<String, dynamic>>> getLectureStudents(int semester,
      {String? branch}) async {
    try {
      final res = await _api.get('/lecture/students', queryParams: {
        'semester': semester,
        if (branch != null) 'branch': branch,
      });
      final raw = res.data['data']['students'] as List? ?? [];
      return raw.map((s) => Map<String, dynamic>.from(s)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load students: $e');
    }
  }

  /// GET /lecture/branches?semester=6
  Future<List<Map<String, dynamic>>> getLectureBranches({int? semester}) async {
    try {
      final res = await _api.get('/lecture/branches',
          queryParams: {if (semester != null) 'semester': semester});
      final raw = res.data['data']['branches'] as List? ?? [];
      return raw.map((b) => Map<String, dynamic>.from(b)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load branches: $e');
    }
  }

  /// GET /lecture/subject-list?semester=6&branch=AIML
  Future<List<String>> getLectureSubjectList(
      {required int semester, String? branch}) async {
    try {
      final res = await _api.get('/lecture/subject-list', queryParams: {
        'semester': semester,
        if (branch != null) 'branch': branch,
      });
      final raw = res.data['data']['subjects'] as List? ?? [];
      return raw.map((s) => s.toString()).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load subject list: $e');
    }
  }

  /// GET /lecture/my-subject?semester=6&branch=AIML
  /// Returns the subject(s) assigned to this faculty for a semester+branch.
  Future<Map<String, dynamic>> getMySubjectAssignment({
    required int semester,
    required String branch,
  }) async {
    try {
      final res = await _api.get('/lecture/my-subject', queryParams: {
        'semester': semester,
        'branch': branch,
      });
      return res.data['data'] as Map<String, dynamic>? ?? {};
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load subject assignment: $e');
    }
  }

  /// GET /lecture/session?subject=OS&classType=theory&date=2024-06-01&semester=6
  Future<Map<String, dynamic>> getLectureSession({
    required String subject,
    required String classType,
    required String date,
    required int semester,
  }) async {
    try {
      final res = await _api.get('/lecture/session', queryParams: {
        'subject': subject,
        'classType': classType,
        'date': date,
        'semester': semester,
      });
      return res.data['data'] as Map<String, dynamic>? ?? {};
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load session: $e');
    }
  }

  /// POST /lecture/session
  Future<Map<String, dynamic>> saveLectureSession({
    required String subject,
    required String classType,
    required String date,
    required int semester,
    required List<Map<String, dynamic>> records,
  }) async {
    try {
      final res = await _api.post('/lecture/session', data: {
        'subject': subject,
        'classType': classType,
        'date': date,
        'semester': semester,
        'records': records,
      });
      return res.data['data'] as Map<String, dynamic>? ?? {};
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to save session: $e');
    }
  }

  /// GET /lecture/history
  Future<Map<String, dynamic>> getLectureHistory({
    String? subject,
    String? classType,
    int? semester,
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final res = await _api.get('/lecture/history', queryParams: {
        if (subject != null) 'subject': subject,
        if (classType != null) 'classType': classType,
        if (semester != null) 'semester': semester,
        'page': page,
        'limit': limit,
      });
      return res.data['data'] as Map<String, dynamic>? ?? {};
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load history: $e');
    }
  }

  /// GET /lecture/subjects
  Future<List<Map<String, dynamic>>> getMyLectureSubjects(
      {int? semester}) async {
    try {
      final res = await _api.get('/lecture/subjects',
          queryParams: {if (semester != null) 'semester': semester});
      final raw = res.data['data']['subjects'] as List? ?? [];
      return raw.map((s) => Map<String, dynamic>.from(s)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load subjects: $e');
    }
  }

  // ── Gemini AI attendance ──────────────────────────────────────────────────

  /// POST /ai-attendance/parse — ask Gemini to parse the prompt, returns preview.
  Future<Map<String, dynamic>> aiParseAttendance({
    required String prompt,
    required int semester,
  }) async {
    try {
      final res = await _api.post('/ai-attendance/parse', data: {
        'prompt': prompt,
        'semester': semester,
      });
      return res.data['data'] as Map<String, dynamic>? ?? {};
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('AI parse failed: $e');
    }
  }

  /// POST /ai-attendance/save — parse + save in one shot.
  Future<Map<String, dynamic>> aiParseAndSave({
    required String prompt,
    required String subject,
    required String classType,
    required String date,
    required int semester,
  }) async {
    try {
      final res = await _api.post('/ai-attendance/save', data: {
        'prompt': prompt,
        'subject': subject,
        'classType': classType,
        'date': date,
        'semester': semester,
      });
      return res.data['data'] as Map<String, dynamic>? ?? {};
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('AI save failed: $e');
    }
  }
}
