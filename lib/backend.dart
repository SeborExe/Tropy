import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Błąd serwera jako krótki kod, np. nick_taken. „offline” oznacza brak połączenia.
class CloudError implements Exception {
  const CloudError(this.code);

  final String code;

  @override
  String toString() => 'CloudError($code)';
}

/// Jedyne miejsce styku z serwerem. W testach zastępuje je atrapa.
abstract class Backend {
  bool get signedIn;
  Future<void> signIn();
  Future<void> signOut();

  /// Wywołuje funkcję z bazy danych.
  Future<Object?> call(String function, [Map<String, Object?> params = const {}]);
}

class SupabaseBackend implements Backend {
  SupabaseBackend(this._client);

  static Future<SupabaseBackend?> start(String url, String key) async {
    if (url.isEmpty || key.isEmpty) return null;
    final supabase = await Supabase.initialize(url: url, publishableKey: key);
    return SupabaseBackend(supabase.client);
  }

  final SupabaseClient _client;

  @override
  bool get signedIn => _client.auth.currentSession != null;

  /// Konto bez hasła i e-maila. Później można je połączyć z kontem Google.
  @override
  Future<void> signIn() => _guard(() => _client.auth.signInAnonymously());

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } on Object {
      // Konto mogło już nie istnieć na serwerze: sesja w telefonie i tak znika.
    }
  }

  @override
  Future<Object?> call(String function, [Map<String, Object?> params = const {}]) =>
      _guard(() => _client.rpc<dynamic>(function, params: params));

  Future<Object?> _guard(Future<dynamic> Function() action) async {
    try {
      return await action().timeout(const Duration(seconds: 20)) as Object?;
    } on PostgrestException catch (e) {
      throw CloudError(RegExp(r'^[a-z_]+$').hasMatch(e.message) ? e.message : 'server');
    } on AuthRetryableFetchException {
      throw const CloudError('offline');
    } on AuthException catch (e) {
      throw CloudError(e.statusCode == '429' ? 'too_fast' : 'server');
    } on SocketException {
      throw const CloudError('offline');
    } on TimeoutException {
      throw const CloudError('offline');
    } on CloudError {
      rethrow;
    } on Object catch (e) {
      // Pakiet http opakowuje błędy sieci we własny typ.
      throw CloudError('$e'.contains('SocketException') || '$e'.contains('ClientException') ? 'offline' : 'server');
    }
  }
}
