import 'dart:async';

import 'package:dio/dio.dart';

import '../auth/token_store.dart';

/// Exchanges a refresh token for a new token pair (refresh-token rotation: the server returns a
/// new refresh token every time and revokes the old one). Implemented by the auth repository.
typedef TokenRefresher = Future<AuthTokens> Function(String refreshToken);

/// Adds the bearer token and transparently refreshes it once on 401. Concurrent 401s share a
/// single refresh call; if refresh fails the session is cleared and [onSessionExpired] fires.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({required this.tokens, required this.refresher, required this.dio, this.onSessionExpired});

  final TokenStore tokens;
  final TokenRefresher refresher;
  final Dio dio;
  final void Function()? onSessionExpired;

  static const skipAuth = 'skipAuth';
  static const _retried = 'authRetried';

  Future<AuthTokens>? _refreshing;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.extra[skipAuth] == true) return handler.next(options);
    var t = await tokens.read();
    if (t != null && t.expired) {
      try {
        t = await _refresh(t.refreshToken);
      } catch (_) {
        await _expire();
        return handler.reject(
          DioException(
            requestOptions: options,
            type: DioExceptionType.badResponse,
            response: Response(requestOptions: options, statusCode: 401),
          ),
        );
      }
    }
    if (t != null) options.headers['Authorization'] = 'Bearer ${t.accessToken}';
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final req = err.requestOptions;
    if (err.response?.statusCode != 401 || req.extra[skipAuth] == true || req.extra[_retried] == true) {
      return handler.next(err);
    }
    final current = await tokens.read();
    if (current == null) return handler.next(err);
    try {
      // If another request already refreshed while this one was in flight, reuse that token:
      // refreshing again would send an already-rotated (revoked) refresh token.
      final sent = req.headers['Authorization'];
      final fresh = sent != null && sent != 'Bearer ${current.accessToken}' && !current.expired
          ? current
          : await _refresh(current.refreshToken);
      req.extra[_retried] = true;
      req.headers['Authorization'] = 'Bearer ${fresh.accessToken}';
      handler.resolve(await dio.fetch<dynamic>(req));
    } catch (_) {
      await _expire();
      handler.next(err);
    }
  }

  Future<AuthTokens> _refresh(String refreshToken) {
    return _refreshing ??= () async {
      try {
        final t = await refresher(refreshToken);
        await tokens.save(t);
        return t;
      } finally {
        _refreshing = null;
      }
    }();
  }

  Future<void> _expire() async {
    await tokens.clear();
    onSessionExpired?.call();
  }
}
