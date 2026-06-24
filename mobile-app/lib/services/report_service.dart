import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/report_model.dart';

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
}
