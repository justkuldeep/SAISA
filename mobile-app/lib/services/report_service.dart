import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/report_model.dart';

/// One report-group option for the coordinator's bulk-export picker.
class ReportGroup {
  final String groupId;
  final String label;
  final int memberCount;
  const ReportGroup(
      {required this.groupId, required this.label, required this.memberCount});

  factory ReportGroup.fromJson(Map<String, dynamic> j) => ReportGroup(
        groupId: j['groupId']?.toString() ?? '',
        label: j['label']?.toString() ?? 'Group',
        memberCount: (j['memberCount'] as num?)?.toInt() ?? 0,
      );
}

/// Status snapshot of an async CSV report job (Feature 4).
class ReportJobStatus {
  final String id;
  final String status; // queued | running | completed | failed
  final int rowCount;
  final String error;

  const ReportJobStatus({
    required this.id,
    required this.status,
    required this.rowCount,
    required this.error,
  });

  bool get isDone => status == 'completed';
  bool get isFailed => status == 'failed';
  bool get isTerminal => isDone || isFailed;

  factory ReportJobStatus.fromJson(Map<String, dynamic> j) => ReportJobStatus(
        id: j['_id']?.toString() ?? '',
        status: j['status']?.toString() ?? 'queued',
        rowCount: (j['rowCount'] as num?)?.toInt() ?? 0,
        error: j['error']?.toString() ?? '',
      );
}

class ReportService {
  final _api = ApiClient();

  /// GET /reports/student/me  (student — own report)
  Future<StudentReport> getMyReport() async {
    try {
      final res = await _api.get('/reports/student/me');
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      return StudentReport.fromJson(
          Map<String, dynamic>.from(data['report'] as Map? ?? {}));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to generate report: $e');
    }
  }

  /// GET /reports/student/:id  (faculty / coordinator)
  Future<StudentReport> getStudentReport(String studentId) async {
    try {
      final res = await _api.get('/reports/student/$studentId');
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      return StudentReport.fromJson(
          Map<String, dynamic>.from(data['report'] as Map? ?? {}));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to generate report: $e');
    }
  }

  // ── Feature 4 — async section/group CSV report jobs ───────────────────────

  /// GET /reports/my-groups — groups the coordinator may report on.
  Future<List<ReportGroup>> getMyReportGroups() async {
    try {
      final res = await _api.get('/reports/my-groups');
      final raw = res.data['data']['groups'] as List? ?? [];
      return raw
          .map((e) => ReportGroup.fromJson(Map<String, dynamic>.from(e)))
          .where((g) => g.groupId.isNotEmpty)
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load report groups: $e');
    }
  }

  /// POST /reports — enqueue an async CSV job. Returns the new jobId.
  Future<String> createReportJob({required String groupId}) async {
    try {
      final res = await _api.post('/reports', data: {'groupId': groupId});
      return res.data['data']['jobId']?.toString() ?? '';
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// GET /reports/:jobId — poll job status.
  Future<ReportJobStatus> getReportJob(String jobId) async {
    try {
      final res = await _api.get('/reports/$jobId');
      return ReportJobStatus.fromJson(
          Map<String, dynamic>.from(res.data['data']['job'] as Map? ?? {}));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// GET /reports/:jobId/download — fetch the completed CSV as text
  /// (authenticated via the Dio interceptor).
  Future<String> downloadReportCsv(String jobId) async {
    try {
      final res = await _api.dio.get(
        '/reports/$jobId/download',
        options: Options(responseType: ResponseType.plain),
      );
      return res.data?.toString() ?? '';
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
