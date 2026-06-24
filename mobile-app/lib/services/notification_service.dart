import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/notification_model.dart';

class NotificationService {
  final _api = ApiClient();

  /// GET /notifications
  Future<Map<String, dynamic>> getMyNotifications({
    bool unreadOnly = false,
    int page = 1,
    int limit = 50,
  }) async {
    try {
      final res = await _api.get('/notifications', queryParams: {
        if (unreadOnly) 'unreadOnly': 'true',
        'page': page,
        'limit': limit,
      });
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      final rawNotifs = data['notifications'] as List? ?? [];
      return {
        'notifications': rawNotifs
            .map(
                (n) => NotificationModel.fromJson(Map<String, dynamic>.from(n)))
            .toList(),
        'unreadCount': (data['unreadCount'] as num?)?.toInt() ?? 0,
        'pagination': data['pagination'],
      };
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load notifications: $e');
    }
  }

  /// PUT /notifications/read
  Future<void> markAsRead({List<String>? ids}) async {
    try {
      await _api.put('/notifications/read', data: {
        if (ids != null && ids.isNotEmpty) 'ids': ids,
      });
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// DELETE /notifications/:id
  Future<void> deleteNotification(String id) async {
    try {
      await _api.delete('/notifications/$id');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
