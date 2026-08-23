import 'package:dio/dio.dart';
import '../constants/app_constants.dart';
import '../storage/app_storage.dart';

class ApiClient {
  static ApiClient? _instance;
  factory ApiClient() {
    // Re-create if baseUrl changes (web vs mobile)
    _instance ??= ApiClient._internal();
    return _instance!;
  }

  late final Dio _dio;
  final _storage = AppStorage();

  ApiClient._internal() {
    // baseUrl is evaluated lazily here — after Flutter engine is ready
    _dio = Dio(BaseOptions(
      baseUrl: AppConstants.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Content-Type': 'application/json'},
    ));

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.read(key: AppConstants.tokenKey);
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onResponse: (response, handler) {
          return handler.next(response);
        },
        onError: (DioException error, handler) {
          // 401 → clear token (handled by auth provider)
          return handler.next(error);
        },
      ),
    );
  }

  /// Reset singleton so next call picks up the correct baseUrl.
  static void reset() => _instance = null;

  Dio get dio => _dio;

  Future<Response> get(String path, {Map<String, dynamic>? queryParams}) =>
      _dio.get(path, queryParameters: queryParams);

  Future<Response> post(String path, {dynamic data}) =>
      _dio.post(path, data: data);

  Future<Response> put(String path, {dynamic data}) =>
      _dio.put(path, data: data);

  Future<Response> patch(String path, {dynamic data}) =>
      _dio.patch(path, data: data);

  Future<Response> delete(String path) => _dio.delete(path);
}
