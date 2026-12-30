import 'package:dio/dio.dart';

import '../../core/constants/app_config.dart';
import 'token_storage.dart';

/// Thrown when the server says the session is over and Margaret must sign in again.
class SignedOutException implements Exception {}

/// Talks to the Smart Dairies backend. Adds the sign-in token to every call
/// and renews it once when it has expired.
class ApiClient {
  ApiClient(this._tokens, {String? baseUrl, Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: baseUrl ?? AppConfig.apiBaseUrl,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
            )) {
    _dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _tokens.accessToken();
        if (token != null && !options.path.startsWith('/auth/login')) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        final request = error.requestOptions;
        final retried = request.extra['retried'] == true;
        if (error.response?.statusCode == 401 && !retried && !request.path.startsWith('/auth/')) {
          if (await _refresh()) {
            request.extra['retried'] = true;
            final token = await _tokens.accessToken();
            request.headers['Authorization'] = 'Bearer $token';
            try {
              return handler.resolve(await _dio.fetch(request));
            } on DioException catch (e) {
              return handler.next(e);
            }
          }
          onSignedOut?.call();
        }
        handler.next(error);
      },
    ));
  }

  final Dio _dio;
  final TokenStorage _tokens;

  /// Called when the session cannot be renewed.
  void Function()? onSignedOut;

  Future<bool> _refresh() async {
    final refresh = await _tokens.refreshToken();
    if (refresh == null) return false;
    try {
      final response = await _dio.post('/auth/refresh', data: {'refresh_token': refresh});
      final data = response.data as Map<String, dynamic>;
      await _tokens.save(access: data['access_token'], refresh: data['refresh_token']);
      return true;
    } on DioException {
      return false;
    }
  }

  Future<Map<String, dynamic>> login(String phone, String pin) async {
    final response = await _dio.post('/auth/login', data: {'phone': phone, 'pin': pin});
    final data = response.data as Map<String, dynamic>;
    final user = data['user'] as Map<String, dynamic>;
    await _tokens.save(access: data['access_token'], refresh: data['refresh_token'], name: user['name']);
    return user;
  }

  Future<void> logout() async {
    try {
      await _dio.post('/auth/logout');
    } on DioException {
      // Signing out on the phone matters more than telling the server.
    }
    await _tokens.clear();
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    final response = await _dio.get(path, queryParameters: query);
    return response.data;
  }

  Future<dynamic> post(String path, Object? body) async {
    final response = await _dio.post(path, data: body);
    return response.data;
  }
}

/// A short message Margaret can understand for a failed call.
String friendlyError(Object error) {
  if (error is DioException) {
    final detail = error.response?.data;
    if (detail is Map && detail['detail'] is String) return detail['detail'];
    switch (error.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return 'No internet right now. Your entries are saved on the phone.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
  return 'Something went wrong. Please try again.';
}

bool isOffline(Object error) =>
    error is DioException &&
    (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout);
