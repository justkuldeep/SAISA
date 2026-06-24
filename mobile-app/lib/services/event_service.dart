import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/event_model.dart';

class EventService {
  final _api = ApiClient();

  /// GET /events
  Future<Map<String, dynamic>> getAllEvents({
    String? status,
    int page = 1,
    int limit = 50,
  }) async {
    try {
      final res = await _api.get('/events', queryParams: {
        if (status != null && status.isNotEmpty) 'status': status,
        'page': page,
        'limit': limit,
      });
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      final rawEvents = data['events'] as List? ?? [];
      return {
        'events': rawEvents
            .map((e) => EventModel.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        'pagination': data['pagination'],
      };
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load events: $e');
    }
  }

  /// GET /events/:id
  Future<EventModel> getEventById(String id) async {
    try {
      final res = await _api.get('/events/$id');
      final event = res.data['data']['event'];
      return EventModel.fromJson(Map<String, dynamic>.from(event));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load event: $e');
    }
  }

  /// POST /events
  Future<EventModel> createEvent({
    required String title,
    required String description,
    required String date,
    required String venue,
    int? maxParticipants,
    int durationDays = 1,
  }) async {
    try {
      final res = await _api.post('/events', data: {
        'title': title,
        'description': description,
        'date': date,
        'venue': venue,
        if (maxParticipants != null) 'maxParticipants': maxParticipants,
        'durationDays': durationDays,
      });
      return EventModel.fromJson(
          Map<String, dynamic>.from(res.data['data']['event']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// PUT /events/:id
  Future<EventModel> updateEvent(
    String id, {
    String? title,
    String? description,
    String? date,
    String? venue,
    String? status,
    int? maxParticipants,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (title != null) body['title'] = title;
      if (description != null) body['description'] = description;
      if (date != null) body['date'] = date;
      if (venue != null) body['venue'] = venue;
      if (status != null) body['status'] = status;
      if (maxParticipants != null) body['maxParticipants'] = maxParticipants;

      final res = await _api.put('/events/$id', data: body);
      return EventModel.fromJson(
          Map<String, dynamic>.from(res.data['data']['event']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// POST /events/:id/register
  Future<void> registerForEvent(String id) async {
    try {
      await _api.post('/events/$id/register');
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// GET /events/my  (faculty only)
  Future<List<EventModel>> getMyEvents() async {
    try {
      final res = await _api.get('/events/my');
      final data = res.data['data'];
      // Backend returns { events: [...] }
      final rawEvents = (data['events'] as List? ?? []);
      return rawEvents
          .map((e) => EventModel.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load my events: $e');
    }
  }
}
