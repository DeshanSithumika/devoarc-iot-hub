import 'dart:convert';
import 'dart:typed_data';

import 'package:devoarc_iot_hub/core/api/api_client.dart';
import 'package:devoarc_iot_hub/core/api/api_error.dart';
import 'package:devoarc_iot_hub/core/api/auth_interceptor.dart';
import 'package:devoarc_iot_hub/core/auth/token_store.dart';
import 'package:devoarc_iot_hub/core/storage/secure_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fake server: accepts only `Bearer <valid>`; counts requests.
class FakeAdapter implements HttpClientAdapter {
  String valid = 'access-1';
  int calls = 0;
  int statusOverride = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    calls++;
    if (statusOverride != 0) return ResponseBody.fromString('{"message":"boom"}', statusOverride, headers: _json);
    final ok = o.headers['Authorization'] == 'Bearer $valid';
    return ok
        ? ResponseBody.fromString(jsonEncode({'ok': true, 'path': o.path}), 200, headers: _json)
        : ResponseBody.fromString('{"message":"unauthorized"}', 401, headers: _json);
  }

  static const _json = {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  };

  @override
  void close({bool force = false}) {}
}

void main() {
  late MemorySecureStore secure;
  late TokenStore tokens;
  late FakeAdapter server;
  late Dio dio;
  late int refreshCalls;
  late bool expired;
  late bool refreshFails;

  setUp(() async {
    secure = MemorySecureStore();
    tokens = TokenStore(secure);
    server = FakeAdapter();
    refreshCalls = 0;
    expired = false;
    refreshFails = false;
    dio = Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = server;
    dio.interceptors.add(
      AuthInterceptor(
        tokens: tokens,
        dio: dio,
        onSessionExpired: () => expired = true,
        refresher: (refresh) async {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          if (refreshFails || refresh != 'refresh-1') throw Exception('revoked');
          server.valid = 'access-2';
          return AuthTokens(accessToken: 'access-2', refreshToken: 'refresh-2', expiresAt: DateTime.now().add(const Duration(hours: 1)));
        },
      ),
    );
    await tokens.save(
      AuthTokens(accessToken: 'access-1', refreshToken: 'refresh-1', expiresAt: DateTime.now().add(const Duration(hours: 1))),
    );
  });

  test('tokens live in the secure store only', () async {
    expect(secure.values.keys, containsAll(['auth.access', 'auth.refresh', 'auth.expiresAt']));
  });

  test('adds the bearer token', () async {
    final r = await dio.get<Map<String, Object?>>('/me');
    expect(r.data!['ok'], isTrue);
  });

  test('on 401 refreshes once (rotating the refresh token) and retries', () async {
    server.valid = 'rotated-on-server';
    // Server rotated keys: first request 401s, refresh issues access-2 which the server accepts.
    final r = await dio.get<Map<String, Object?>>('/me');
    expect(r.data!['ok'], isTrue);
    expect(refreshCalls, 1);
    final t = await tokens.read();
    expect(t!.accessToken, 'access-2');
    expect(t.refreshToken, 'refresh-2');
  });

  test('concurrent 401s share one refresh call', () async {
    server.valid = 'rotated-on-server';
    final results = await Future.wait([for (var i = 0; i < 5; i++) dio.get<Map<String, Object?>>('/r$i')]);
    expect(results.every((r) => r.data!['ok'] == true), isTrue);
    expect(refreshCalls, 1);
  });

  test('expired access token is refreshed before the request', () async {
    await tokens.save(
      AuthTokens(accessToken: 'access-1', refreshToken: 'refresh-1', expiresAt: DateTime.now().subtract(const Duration(minutes: 1))),
    );
    await dio.get<Object?>('/me');
    expect(refreshCalls, 1);
    expect(server.calls, 1);
  });

  test('failed refresh clears the session and reports expiry', () async {
    server.valid = 'rotated-on-server';
    refreshFails = true;
    await expectLater(dio.get<Object?>('/me'), throwsA(isA<DioException>()));
    expect(expired, isTrue);
    expect(await tokens.read(), isNull);
  });

  group('ApiClient', () {
    test('refuses to call when cloud is not configured', () async {
      final c = ApiClient(dio, enabled: false);
      await expectLater(c.get('/x', (j) => j), throwsA(isA<ApiError>().having((e) => e.kind, 'kind', ApiErrorKind.notConfigured)));
      expect(server.calls, 0);
    });

    test('maps server errors and rejects malformed responses', () async {
      final c = ApiClient(dio, enabled: true);
      server.statusOverride = 503;
      await expectLater(c.get('/x', (j) => j), throwsA(isA<ApiError>().having((e) => e.kind, 'kind', ApiErrorKind.server)));
      server.statusOverride = 0;
      await expectLater(
        c.get<int>('/x', (j) => (j! as Map)['missing']! as int),
        throwsA(isA<ApiError>().having((e) => e.message, 'message', contains('Unexpected response'))),
      );
    });
  });
}
