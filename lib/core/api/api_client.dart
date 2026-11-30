import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/configuration/app_config.dart';
import '../auth/token_store.dart';
import 'api_error.dart';
import 'auth_interceptor.dart';

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());

/// Typed access to the DevoArc platform API. All requests go through here so base URL, timeouts,
/// auth and error mapping are applied in one place.
class ApiClient {
  ApiClient(this.dio, {required this.enabled});

  final Dio dio;
  final bool enabled;

  Future<T> get<T>(String path, T Function(Object? json) parse, {Map<String, Object?>? query, CancelToken? cancel}) =>
      _run(() => dio.get<Object?>(path, queryParameters: query, cancelToken: cancel), parse);

  Future<T> post<T>(String path, T Function(Object? json) parse, {Object? body, CancelToken? cancel, bool auth = true}) => _run(
    () => dio.post<Object?>(
      path,
      data: body,
      cancelToken: cancel,
      options: Options(extra: {AuthInterceptor.skipAuth: !auth}),
    ),
    parse,
  );

  Future<T> _run<T>(Future<Response<Object?>> Function() call, T Function(Object? json) parse) async {
    if (!enabled) throw ApiError.notConfigured;
    try {
      final r = await call();
      try {
        return parse(r.data);
      } catch (_) {
        // Response validation failed: never pass a half-parsed object into the app.
        throw const ApiError(ApiErrorKind.server, 'Unexpected response from the server.');
      }
    } catch (e) {
      throw ApiError.from(e);
    }
  }
}

/// A page of results from a paginated endpoint.
class Page<T> {
  const Page(this.items, {this.nextCursor});
  final List<T> items;
  final String? nextCursor;
  bool get hasMore => nextCursor != null;
}

/// Set by the auth feature once it knows how to refresh; null in local mode.
final tokenRefresherProvider = Provider<TokenRefresher?>((ref) => null);

/// Called when refresh fails and the session ends.
final sessionExpiredCallbackProvider = Provider<void Function()?>((ref) => null);

final dioProvider = Provider<Dio>((ref) {
  final cfg = ref.watch(appConfigProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: cfg.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 20),
      responseType: ResponseType.json,
      headers: {'Accept': 'application/json', 'X-Client': 'devoarc-iot-hub/${cfg.coreVersion}'},
    ),
  );
  final refresher = ref.watch(tokenRefresherProvider);
  if (refresher != null) {
    dio.interceptors.add(
      AuthInterceptor(
        tokens: ref.watch(tokenStoreProvider),
        refresher: refresher,
        dio: dio,
        onSessionExpired: ref.watch(sessionExpiredCallbackProvider),
      ),
    );
  }
  ref.onDispose(dio.close);
  return dio;
});

final apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(ref.watch(dioProvider), enabled: ref.watch(appConfigProvider).cloudEnabled),
);
