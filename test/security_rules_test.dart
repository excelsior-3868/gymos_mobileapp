import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymos_mobile/services/api_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  tearDown(() {
    ApiService.testClient = null;
    ApiService.appCheckTokenProvider = () async => null;
    ApiService.setToken(null);
    ApiService.onUnauthorized = null;
    ApiService.onMustChangePassword = null;
    ApiService.onAppCheckFailed = null;
    ApiService.onAccountDisabled = null;
    ApiService.onRateLimited = null;
  });

  group('ApiService App Check header', () {
    test('attaches X-Firebase-AppCheck on /portal/auth/login before Bearer token exists', () async {
      Map<String, String>? capturedHeaders;
      ApiService.appCheckTokenProvider = () async => 'appcheck-test-token';
      ApiService.testClient = MockClient((req) async {
        capturedHeaders = req.headers;
        return http.Response(jsonEncode({'token': 'jwt-1', 'mustChangePassword': true}), 200);
      });

      final res = await ApiService.post('/portal/auth/login', body: {'username': 'G1', 'password': 'G1'});
      expect(res['mustChangePassword'], isTrue);
      expect(capturedHeaders?['X-Firebase-AppCheck'], 'appcheck-test-token');
      expect(capturedHeaders?.containsKey('Authorization'), isFalse);
    });

    test('attaches both Authorization and X-Firebase-AppCheck on authenticated /portal calls', () async {
      Map<String, String>? capturedHeaders;
      ApiService.setToken('member-jwt');
      ApiService.appCheckTokenProvider = () async => 'appcheck-test-token';
      ApiService.testClient = MockClient((req) async {
        capturedHeaders = req.headers;
        return http.Response(jsonEncode({'ok': true}), 200);
      });

      await ApiService.get('/portal/me');
      expect(capturedHeaders?['Authorization'], 'Bearer member-jwt');
      expect(capturedHeaders?['X-Firebase-AppCheck'], 'appcheck-test-token');
    });

    test('still sends request without X-Firebase-AppCheck when App Check throws or returns null', () async {
      Map<String, String>? capturedHeaders;
      ApiService.appCheckTokenProvider = () async => throw Exception('App Check offline');
      ApiService.testClient = MockClient((req) async {
        capturedHeaders = req.headers;
        return http.Response(jsonEncode({'gymName': 'FitMaxim'}), 200);
      });

      final res = await ApiService.get('/portal/branding');
      expect(res['gymName'], 'FitMaxim');
      expect(capturedHeaders?.containsKey('X-Firebase-AppCheck'), isFalse);
    });
  });

  group('ApiService status code handling', () {
    test('401 invokes onUnauthorized when a token is active', () async {
      var unauthorizedCalls = 0;
      ApiService.setToken('dead-jwt');
      ApiService.appCheckTokenProvider = () async => null;
      ApiService.onUnauthorized = () => unauthorizedCalls++;
      ApiService.testClient = MockClient(
        (_) async => http.Response(jsonEncode({'message': 'Token expired'}), 401),
      );

      await expectLater(
        () => ApiService.get('/portal/me'),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 401)),
      );
      expect(unauthorizedCalls, 1);
    });

    test('403 MUST_CHANGE_PASSWORD invokes onMustChangePassword without logging out', () async {
      var mustChangeCalls = 0;
      var unauthorizedCalls = 0;
      var disabledCalls = 0;
      ApiService.setToken('restricted-jwt');
      ApiService.appCheckTokenProvider = () async => null;
      ApiService.onMustChangePassword = () => mustChangeCalls++;
      ApiService.onUnauthorized = () => unauthorizedCalls++;
      ApiService.onAccountDisabled = (_) => disabledCalls++;
      ApiService.testClient = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'MUST_CHANGE_PASSWORD',
            'message': 'Arbitrary text should not matter.',
          }),
          403,
        ),
      );

      await expectLater(
        () => ApiService.get('/portal/me'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.status, 'status', 403)
              .having((e) => e.code, 'code', 'MUST_CHANGE_PASSWORD'),
        ),
      );
      expect(mustChangeCalls, 1);
      expect(unauthorizedCalls, 0);
      expect(disabledCalls, 0);
    });

    test('403 APP_CHECK_FAILED invokes onAppCheckFailed without logging out', () async {
      String? appCheckMsg;
      var disabledCalls = 0;
      ApiService.setToken('active-jwt');
      ApiService.appCheckTokenProvider = () async => null;
      ApiService.onAppCheckFailed = (m) => appCheckMsg = m;
      ApiService.onAccountDisabled = (_) => disabledCalls++;
      ApiService.testClient = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'code': 'APP_CHECK_FAILED',
            'message': 'Please update the app.',
          }),
          403,
        ),
      );

      await expectLater(
        () => ApiService.get('/portal/me'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.status, 'status', 403)
              .having((e) => e.code, 'code', 'APP_CHECK_FAILED'),
        ),
      );
      expect(appCheckMsg, 'Please update the app.');
      expect(disabledCalls, 0);
    });

    test('403 with no code invokes onAccountDisabled when signed in', () async {
      String? disabledMsg;
      var mustChangeCalls = 0;
      ApiService.setToken('active-jwt');
      ApiService.appCheckTokenProvider = () async => null;
      ApiService.onAccountDisabled = (m) => disabledMsg = m;
      ApiService.onMustChangePassword = () => mustChangeCalls++;
      ApiService.testClient = MockClient(
        (_) async => http.Response(
          jsonEncode({'message': 'Mobile app login is disabled for your account.'}),
          403,
        ),
      );

      await expectLater(
        () => ApiService.get('/portal/me'),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );
      expect(disabledMsg, 'Mobile app login is disabled for your account.');
      expect(mustChangeCalls, 0);
    });

    test('429 invokes onRateLimited without logging out', () async {
      String? rateMsg;
      var unauthorizedCalls = 0;
      ApiService.setToken('active-jwt');
      ApiService.appCheckTokenProvider = () async => null;
      ApiService.onRateLimited = (m) => rateMsg = m;
      ApiService.onUnauthorized = () => unauthorizedCalls++;
      ApiService.testClient = MockClient(
        (_) async => http.Response(
          jsonEncode({'message': 'Too many attempts. Please try again in 15 minutes.'}),
          429,
        ),
      );

      await expectLater(
        () => ApiService.post('/portal/auth/login', body: {'username': 'G1', 'password': 'bad'}),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 429)),
      );
      expect(rateMsg, 'Too many attempts. Please try again in 15 minutes.');
      expect(unauthorizedCalls, 0);
    });
  });
}
