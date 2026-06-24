import 'package:dio/dio.dart';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/user_model.dart';

class UserService {
  final _api = ApiClient();

  /// GET /users/students
  Future<Map<String, dynamic>> getStudents({
    int? semester,
    String? search,
    int page = 1,
    int limit = 100,
  }) async {
    try {
      final res = await _api.get('/users/students', queryParams: {
        if (semester != null) 'semester': semester,
        if (search != null && search.isNotEmpty) 'search': search,
        'page': page,
        'limit': limit,
      });
      final data = res.data['data'] as Map<String, dynamic>? ?? {};
      final rawStudents = data['students'] as List? ?? [];
      return {
        'students': rawStudents
            .map((s) => UserModel.fromJson(Map<String, dynamic>.from(s)))
            .toList(),
        'pagination': data['pagination'] ?? {'total': rawStudents.length},
      };
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    } catch (e) {
      throw ApiException('Failed to load students: $e');
    }
  }

  /// GET /users/students/:id
  Future<UserModel> getStudentById(String id) async {
    try {
      final res = await _api.get('/users/students/$id');
      return UserModel.fromJson(
          Map<String, dynamic>.from(res.data['data']['student']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  /// PUT /users/profile
  Future<UserModel> updateProfile({
    String? name,
    String? department,
    int? semester,
    String? profileImage,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (name != null) body['name'] = name;
      if (department != null) body['department'] = department;
      if (semester != null) body['semester'] = semester;
      if (profileImage != null) body['profileImage'] = profileImage;

      final res = await _api.put('/users/profile', data: body);
      return UserModel.fromJson(
          Map<String, dynamic>.from(res.data['data']['user']));
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }
}
