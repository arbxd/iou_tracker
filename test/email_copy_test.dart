import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:iou_tracker/services/ledger_store.dart';
import 'package:iou_tracker/services/supabase_service.dart';

void main() {
  const email = 'asha@example.test';
  const owner = 'original-email-account';
  const date = '2026-12-01T14:30:00Z';
  var changeDuringCopy = false;
  var reads = 0;
  var signedOut = false;

  Future<http.Response> v1(http.Request request) async {
    http.Response reply(Object value, [int status = 200]) =>
        http.Response(jsonEncode(value), status,
            request: request, headers: {'content-type': 'application/json'});
    final path = request.url.path;
    if (path == '/auth/v1/token') {
      expect(jsonDecode(request.body)['email'], email);
      return reply({
        'user': {'id': owner, 'email': email},
        'access_token': 'source-session',
        'token_type': 'bearer',
        'refresh_token': 'source-refresh'
      });
    }
    expect(request.headers['Authorization'], 'Bearer source-session');
    if (path == '/auth/v1/logout') {
      expect(request.url.queryParameters['scope'], 'local');
      signedOut = true;
      return http.Response('', 204);
    }
    if (path == '/rest/v1/rpc/iou_read_ledger') {
      return reply(
          {'code': 'PGRST202', 'message': 'Function does not exist'}, 404);
    }
    expect(request.method, 'GET');
    if (request.url.queryParameters['offset'] != '0') return reply([]);
    if (path == '/rest/v1/people') {
      expect(request.url.queryParameters['user_id'], 'eq.$owner');
      reads++;
      return reply([
        {'id': 'p', 'user_id': owner, 'name': 'Asha', 'created_at': date}
      ]);
    }
    if (path == '/rest/v1/debts') {
      return reply([
        {
          'id': 'd',
          'user_id': owner,
          'person_id': 'p',
          'amount': changeDuringCopy && reads == 2 ? 90 : 80,
          'amount_paid': 30,
          'type': 'lent',
          'status': 'partially_paid',
          'created_at': date
        }
      ]);
    }
    expect(path, '/rest/v1/payments');
    return reply([
      {'id': 'payment', 'debt_id': 'd', 'amount': 30, 'created_at': date}
    ]);
  }

  setUp(() {
    reads = 0;
    signedOut = false;
    changeDuringCopy = false;
  });

  test(
      'copy authenticates, reads an unmodified v1 project twice and signs out only the source session',
      () async {
    final source = await SupabaseService.readForCopy(email, 'demo-password',
        httpClient: MockClient(v1));
    expect(source.owner, owner);
    expect(source.book.balances, {'p': 5000});
    expect(reads, 2);
    expect(signedOut, isTrue);
  });

  test('copy rejects an inconsistent v1 export and closes its session',
      () async {
    changeDuringCopy = true;
    await expectLater(
        SupabaseService.readForCopy(email, 'demo-password',
            httpClient: MockClient(v1)),
        throwsA(isA<LedgerChanged>()));
    expect(signedOut, isTrue);
  });
}
