import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/event_attendance_model.dart';

class EventAttendanceService {
  final _api = ApiClient();

  /// GET /event-attendance/my  (student)
  Future<List<Map<String, dynamic>>> getMyActivityAttendance() async {
    try {
      final res = await _api.get('/event-attendance/my');
      final data = res.data['data'];
      final raw = data['activities'] as List? ?? [];
      return raw.map((e) => Map<String, dynamic>.from(e)).toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load activity attendance: $e');
    }
  }

  /// POST /event-attendance/verify-request  (student)
  Future<VerificationRequestModel> submitVerificationRequest({
    required String eventId,
    int day = 1,
    String reason = '',
  }) async {
    try {
      final res = await _api.post('/event-attendance/verify-request', data: {
        'eventId': eventId,
        'day': day,
        'reason': reason,
      });
      return VerificationRequestModel.fromJson(
          Map<String, dynamic>.from(res.data['data']['request']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// GET /event-attendance/verification-requests  (faculty)
  Future<Map<String, dynamic>> getVerificationRequests({
    String status = 'pending',
    String? eventId,
  }) async {
    try {
      final res = await _api.get(
        '/event-attendance/verification-requests',
        queryParams: {
          'status': status,
          if (eventId != null) 'eventId': eventId,
        },
      );
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      final rawReqs = data['requests'] as List? ?? [];
      return {
        'requests': rawReqs
            .map((r) =>
                VerificationRequestModel.fromJson(Map<String, dynamic>.from(r)))
            .toList(),
        'myEvents': data['myEvents'] ?? [],
      };
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load verification requests: $e');
    }
  }

  /// PUT /event-attendance/verification-requests/:id/approve  (faculty)
  Future<VerificationRequestModel> approveRequest(
    String id, {
    String facultyNote = '',
  }) async {
    try {
      final res = await _api.put(
        '/event-attendance/verification-requests/$id/approve',
        data: {'facultyNote': facultyNote},
      );
      return VerificationRequestModel.fromJson(
          Map<String, dynamic>.from(res.data['data']['request']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// PUT /event-attendance/verification-requests/:id/reject  (faculty)
  Future<VerificationRequestModel> rejectRequest(
    String id, {
    String facultyNote = '',
  }) async {
    try {
      final res = await _api.put(
        '/event-attendance/verification-requests/$id/reject',
        data: {'facultyNote': facultyNote},
      );
      return VerificationRequestModel.fromJson(
          Map<String, dynamic>.from(res.data['data']['request']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// POST /event-attendance/mark  (faculty)
  Future<void> markEventAttendanceManual({
    required String eventId,
    int day = 1,
    required List<Map<String, dynamic>> records,
  }) async {
    try {
      await _api.post('/event-attendance/mark', data: {
        'eventId': eventId,
        'day': day,
        'records': records,
      });
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// GET /event-attendance/event/:eventId  (faculty + coordinator)
  Future<Map<String, dynamic>> getEventAttendance(
    String eventId, {
    int? day,
  }) async {
    try {
      final res = await _api.get(
        '/event-attendance/event/$eventId',
        queryParams: {if (day != null) 'day': day},
      );
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      // Normalise participants list
      final rawParts = data['participants'] as List? ?? [];
      final participants = rawParts.map((p) {
        final map = Map<String, dynamic>.from(p);
        // days map keys come as integers from Mongo — convert to String keys
        final rawDays = map['days'];
        if (rawDays is Map) {
          map['days'] = {
            for (final e in rawDays.entries) e.key.toString(): e.value
          };
        } else {
          map['days'] = <String, dynamic>{};
        }
        return map;
      }).toList();

      return {
        'event': data['event'],
        'participants': participants,
        'rawRecords': data['rawRecords'] ?? [],
        'totalDays': (data['totalDays'] as num?)?.toInt() ?? 1,
      };
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load event attendance: $e');
    }
  }

  /// GET /event-attendance/coordinator/overview  (coordinator)
  Future<Map<String, dynamic>> getCoordinatorOverview() async {
    try {
      final res = await _api.get('/event-attendance/coordinator/overview');
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      return data;
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load coordinator overview: $e');
    }
  }
}
