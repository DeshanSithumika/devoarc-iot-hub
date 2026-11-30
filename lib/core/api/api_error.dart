import 'package:dio/dio.dart';

enum ApiErrorKind { offline, timeout, unauthorized, forbidden, notFound, validation, server, cancelled, notConfigured, unknown }

/// The only error type that leaves the data layer for HTTP calls.
class ApiError implements Exception {
  const ApiError(this.kind, this.message, {this.statusCode});
  final ApiErrorKind kind;
  final String message;
  final int? statusCode;

  static const notConfigured = ApiError(ApiErrorKind.notConfigured, 'DevoArc cloud services are not configured in this build.');

  factory ApiError.from(Object e) {
    if (e is ApiError) return e;
    if (e is DioException) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return const ApiError(ApiErrorKind.timeout, 'The server took too long to respond.');
        case DioExceptionType.cancel:
          return const ApiError(ApiErrorKind.cancelled, 'Request cancelled.');
        case DioExceptionType.connectionError:
          return const ApiError(ApiErrorKind.offline, 'No connection to DevoArc. Check your internet connection.');
        case DioExceptionType.badResponse:
          final code = e.response?.statusCode ?? 0;
          final kind = switch (code) {
            401 => ApiErrorKind.unauthorized,
            403 => ApiErrorKind.forbidden,
            404 => ApiErrorKind.notFound,
            400 || 409 || 422 => ApiErrorKind.validation,
            >= 500 => ApiErrorKind.server,
            _ => ApiErrorKind.unknown,
          };
          return ApiError(kind, _serverMessage(e.response?.data) ?? 'Request failed ($code).', statusCode: code);
        default:
          return const ApiError(ApiErrorKind.unknown, 'Something went wrong.');
      }
    }
    return const ApiError(ApiErrorKind.unknown, 'Something went wrong.');
  }

  static String? _serverMessage(Object? data) {
    if (data is Map && data['message'] is String) return data['message'] as String;
    return null;
  }

  @override
  String toString() => message;
}
