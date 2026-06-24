import 'package:dio/dio.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  factory ApiException.fromDioError(DioException e) {
    String msg = 'Something went wrong. Please try again.';

    try {
      final data = e.response?.data;
      if (data is Map && data['message'] != null) {
        msg = data['message'].toString();
        return ApiException(msg, statusCode: e.response?.statusCode);
      }
    } catch (_) {}

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        msg = 'Connection timed out. Check your network.';
        break;
      case DioExceptionType.connectionError:
        msg =
            'Cannot reach server. Make sure the backend is running on port 5000.';
        break;
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode;
        if (code == 401)
          msg = 'Session expired. Please log in again.';
        else if (code == 403)
          msg = 'You are not authorized for this action.';
        else if (code == 404)
          msg = 'Resource not found.';
        else if (code != null && code >= 500)
          msg = 'Server error. Please try again later.';
        break;
      default:
        break;
    }

    return ApiException(msg, statusCode: e.response?.statusCode);
  }

  @override
  String toString() => message;
}
