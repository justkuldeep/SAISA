import 'package:dio/dio.dart';
import 'dart:convert';
import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../core/constants/app_constants.dart';
import '../core/storage/app_storage.dart';
import '../models/user_model.dart';

class AuthService {
  final _api = ApiClient();
  final _storage = AppStorage();

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
    required String role,
  }) async {
    try {
      final res = await _api.post('/auth/login', data: {
        'email': email,
        'password': password,
        'role': role,
      });
      final data = res.data['data'];
      await _storage.write(key: AppConstants.tokenKey, value: data['token']);
      await _storage.write(
        key: AppConstants.userKey,
        value: jsonEncode(data['user']),
      );
      return data;
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    required String role,
    String? enrollmentNumber,
    String? department,
    int? semester,
  }) async {
    try {
      final body = {
        'name': name,
        'email': email,
        'password': password,
        'role': role,
        if (department != null) 'department': department,
        if (role == 'student' && enrollmentNumber != null)
          'enrollmentNumber': enrollmentNumber,
        if (role == 'student' && semester != null) 'semester': semester,
      };
      final res = await _api.post('/auth/register', data: body);
      final data = res.data['data'];
      await _storage.write(key: AppConstants.tokenKey, value: data['token']);
      await _storage.write(
        key: AppConstants.userKey,
        value: jsonEncode(data['user']),
      );
      return data;
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<UserModel> getMe() async {
    try {
      final res = await _api.get('/auth/me');
      return UserModel.fromJson(res.data['data']['user']);
    } on DioException catch (e) {
      throw ApiException.fromDioError(e);
    }
  }

  Future<void> logout() async {
    await _storage.delete(key: AppConstants.tokenKey);
    await _storage.delete(key: AppConstants.userKey);
  }

  Future<UserModel?> getCachedUser() async {
    try {
      final raw = await _storage.read(key: AppConstants.userKey);
      if (raw == null) return null;
      return UserModel.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<String?> getToken() async {
    try {
      return await _storage.read(key: AppConstants.tokenKey);
    } catch (_) {
      return null;
    }
  }
}
