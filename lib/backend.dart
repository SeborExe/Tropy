import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Błąd serwera jako krótki kod, np. nick_taken. „offline” oznacza brak połączenia.
class CloudError implements Exception {
  const CloudError(this.code, [this.detail]);

  final String code;

  /// Techniczny opis, pokazywany tylko przy błędach ustawień.
  final String? detail;

  @override
  String toString() => 'CloudError($code)';
}

/// Jedyne miejsce styku z serwerem. W testach zastępuje je atrapa.
abstract class Backend {
  bool get signedIn;
  Future<void> signIn();
  Future<void> signOut();

  /// Zalogowany użytkownik, także anonimowy.
  String? get userId;
  String? get accessToken;

  /// Czy logowanie Google jest ustawione.
  bool get hasGoogle;

  /// Adres połączonego konta Google albo null.
  String? get googleEmail;

  /// Pokazuje wybór konta Google i zwraca potwierdzenie tożsamości.
  Future<String> askGoogle();

  /// Dołącza Google do obecnego konta. Kod google_taken: to Google ma już inne konto w Tropach.
  Future<void> linkGoogle(String token);

  /// Loguje na konto przypisane do Google albo tworzy nowe.
  Future<void> signInGoogle(String token);

  /// Wysyła zdjęcie do zasobnika z opiniami.
  Future<void> uploadPhoto(String path, Uint8List jpg);

  Future<void> removePhotos(List<String> paths);

  /// Wszystkie pliki zalogowanego użytkownika.
  Future<List<String>> myPhotos();

  /// Publiczny adres zdjęcia.
  String photoUrl(String path);

  /// Usuwa konto razem ze zdjęciami, choć telefon jest już zalogowany na inne.
  Future<void> deleteAccountOf(String accessToken);

  /// Wywołuje funkcję z bazy danych.
  Future<Object?> call(String function, [Map<String, Object?> params = const {}]);
}

class SupabaseBackend implements Backend {
  SupabaseBackend(this._client, {this.googleClientId = ''});

  static Future<SupabaseBackend?> start(String url, String key, String googleClientId) async {
    if (url.isEmpty || key.isEmpty) return null;
    final supabase = await Supabase.initialize(url: url, publishableKey: key);
    return SupabaseBackend(supabase.client, googleClientId: googleClientId);
  }

  final SupabaseClient _client;
  final String googleClientId;
  Future<void>? _googleReady;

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
    if (_googleReady == null) return;
    try {
      // Dzięki temu następnym razem znów można wybrać konto Google.
      await GoogleSignIn.instance.signOut();
    } on Object {
      // Bez znaczenia dla wylogowania z Tropów.
    }
  }

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  String? get accessToken => _client.auth.currentSession?.accessToken;

  @override
  bool get hasGoogle => googleClientId.isNotEmpty;

  @override
  String? get googleEmail {
    final user = _client.auth.currentUser;
    return user == null || user.isAnonymous ? null : user.email;
  }

  @override
  Future<String> askGoogle() async {
    try {
      await (_googleReady ??= GoogleSignIn.instance.initialize(serverClientId: googleClientId));
      final account = await GoogleSignIn.instance.authenticate();
      final token = account.authentication.idToken;
      if (token == null) throw const CloudError('google_setup', 'brak idToken');
      return token;
    } on GoogleSignInException catch (e) {
      throw switch (e.code) {
        // Android zgłasza tak również część błędów ustawień.
        GoogleSignInExceptionCode.canceled ||
        GoogleSignInExceptionCode.interrupted => const CloudError('google_canceled'),
        _ when '${e.description}'.contains('No credential') => const CloudError('google_none'),
        _ => CloudError('google_setup', '${e.code.name}: ${e.description ?? ''}'),
      };
    }
  }

  @override
  Future<void> linkGoogle(String token) =>
      _guard(() => _client.auth.linkIdentityWithIdToken(provider: OAuthProvider.google, idToken: token));

  @override
  Future<void> signInGoogle(String token) =>
      _guard(() => _client.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: token));

  static const _bucket = 'review-photos';

  @override
  Future<void> uploadPhoto(String path, Uint8List jpg) => _guard(
    () => _client.storage
        .from(_bucket)
        .uploadBinary(
          path,
          jpg,
          // Nazwa pliku jest zawsze nowa, więc telefon może go trzymać rok.
          fileOptions: const FileOptions(contentType: 'image/jpeg', cacheControl: '31536000'),
          retryAttempts: 2,
        ),
    seconds: 60,
  );

  @override
  Future<void> removePhotos(List<String> paths) => _remove(_client.storage, paths);

  Future<void> _remove(SupabaseStorageClient storage, List<String> paths) async {
    for (var i = 0; i < paths.length; i += 100) {
      await _guard(() => storage.from(_bucket).remove(paths.skip(i).take(100).toList()));
    }
  }

  @override
  Future<List<String>> myPhotos() => _list(_client.storage, userId!);

  Future<List<String>> _list(SupabaseStorageClient storage, String user) async {
    final names = <String>[];
    while (true) {
      final page =
          (await _guard(
                () => storage.from(_bucket).list(
                  path: user,
                  searchOptions: SearchOptions(limit: 100, offset: names.length),
                ),
              ))!
              as List<FileObject>;
      names.addAll([for (final file in page) '$user/${file.name}']);
      if (page.length < 100) return names;
    }
  }

  @override
  String photoUrl(String path) => _client.storage.from(_bucket).getPublicUrl(path);

  @override
  Future<void> deleteAccountOf(String accessToken) async {
    final storage = SupabaseStorageClient(_client.storage.url, {
      ..._client.storage.headers,
      'Authorization': 'Bearer $accessToken',
    });
    final id = _subject(accessToken);
    await _remove(storage, await _list(storage, id));
    await _guard(() => _client.rpc<dynamic>('delete_account').setHeader('Authorization', 'Bearer $accessToken'));
  }

  /// Id użytkownika zapisane w tokenie.
  static String _subject(String token) {
    final payload = utf8.decode(base64Url.decode(base64Url.normalize(token.split('.')[1])));
    return (jsonDecode(payload) as Map)['sub'] as String;
  }

  @override
  Future<Object?> call(String function, [Map<String, Object?> params = const {}]) =>
      _guard(() => _client.rpc<dynamic>(function, params: params));

  Future<Object?> _guard(Future<dynamic> Function() action, {int seconds = 20}) async {
    try {
      return await action().timeout(Duration(seconds: seconds)) as Object?;
    } on PostgrestException catch (e) {
      throw CloudError(RegExp(r'^[a-z_]+$').hasMatch(e.message) ? e.message : 'server');
    } on StorageException catch (e) {
      debugPrint('Zdjęcia: $e');
      throw const CloudError('photo_failed');
    } on AuthRetryableFetchException {
      throw const CloudError('offline');
    } on AuthException catch (e) {
      throw switch (e) {
        AuthException(statusCode: '429') => const CloudError('too_fast'),
        AuthException(code: 'identity_already_exists' || 'email_exists') => const CloudError('google_taken'),
        AuthException(code: 'provider_disabled' || 'manual_linking_disabled') ||
        AuthException(message: 'Bad ID token') => CloudError('google_setup', e.message),
        _ when e.message.contains('id_token') || e.message.contains('nonce') => CloudError('google_setup', e.message),
        _ => const CloudError('server'),
      };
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
