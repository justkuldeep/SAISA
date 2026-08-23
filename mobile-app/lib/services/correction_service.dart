import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/correction_model.dart';

/// Feature 1 — Attendance Issue Solver (CorrectionRequest flow).
///
/// Wraps `/api/corrections`. On approve, the backend appends an append-only
/// attendance row (source:"correction") and bumps the AttendanceSummary, so
/// the student's % updates immediately — the app just refreshes.
class CorrectionService {
  final _api = ApiClient();

  /// The student's subjects (with catalog ids + component) for the form.
  /// Sourced from the threshold tracker so we reuse the precomputed summary.
  Future<List<CorrectionSubjectOption>> getMySubjects(String myStudentId) async {
    try {
      final res = await _api.get('/insights/threshold/$myStudentId');
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      final raw = data['subjects'] as List? ?? [];
      return raw
          .map((e) =>
              CorrectionSubjectOption.fromThresholdJson(Map<String, dynamic>.from(e)))
          .where((o) => o.subjectId.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load your subjects: $e');
    }
  }

  /// POST /corrections — raise a daily (per-lecture) correction.
  Future<CorrectionRequest> createDailyCorrection({
    required String subjectId,
    required String component,
    required DateTime attendanceDate,
    String reason = '',
  }) async {
    try {
      final res = await _api.post('/corrections', data: {
        'requestType': 'daily',
        'subjectId': subjectId,
        'component': component,
        'attendanceDate': attendanceDate.toIso8601String(),
        'reason': reason,
      });
      return CorrectionRequest.fromJson(
          Map<String, dynamic>.from(res.data['data']['request']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// POST /corrections — raise an event (per-event) correction.
  Future<CorrectionRequest> createEventCorrection({
    required String eventId,
    int? day,
    String reason = '',
  }) async {
    try {
      final res = await _api.post('/corrections', data: {
        'requestType': 'event',
        'eventId': eventId,
        if (day != null) 'day': day,
        'reason': reason,
      });
      return CorrectionRequest.fromJson(
          Map<String, dynamic>.from(res.data['data']['request']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// GET /corrections/mine — student's own requests + live status.
  Future<List<CorrectionRequest>> getMyCorrections() async {
    try {
      final res = await _api.get('/corrections/mine');
      final raw = res.data['data']['requests'] as List? ?? [];
      return raw
          .map((e) => CorrectionRequest.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load your requests: $e');
    }
  }

  /// GET /corrections/inbox — assigned inbox for faculty / coordinator.
  Future<List<CorrectionRequest>> getInbox({String status = 'pending'}) async {
    try {
      final res =
          await _api.get('/corrections/inbox', queryParams: {'status': status});
      final raw = res.data['data']['requests'] as List? ?? [];
      return raw
          .map((e) => CorrectionRequest.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load inbox: $e');
    }
  }

  /// PATCH /corrections/:id/approve
  Future<void> approve(String id, {String facultyNote = ''}) async {
    try {
      await _api.patch('/corrections/$id/approve', data: {'facultyNote': facultyNote});
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// PATCH /corrections/:id/reject
  Future<void> reject(String id, {String facultyNote = ''}) async {
    try {
      await _api.patch('/corrections/$id/reject', data: {'facultyNote': facultyNote});
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
