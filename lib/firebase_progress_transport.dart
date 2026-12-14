import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud_progress_transport.dart';
import 'firebase_options.dart';

/// Firebase verifies the platform account's identity. Saves belong to the resulting
/// Firebase UID and never consume the player's personal iCloud storage.
class FirebaseProgressTransport implements CloudAccountTransport {
  bool get _google => defaultTargetPlatform == TargetPlatform.android;
  static Future<void>? _googleInitialization;

  Future<AuthCredential> _googleCredential() async {
    try {
      await (_googleInitialization ??= GoogleSignIn.instance.initialize());
    } catch (_) {
      _googleInitialization = null;
      rethrow;
    }
    final account = await GoogleSignIn.instance.authenticate();
    final token = account.authentication.idToken;
    if (token == null || token.isEmpty) {
      throw PlatformException(code: 'unavailable');
    }
    return GoogleAuthProvider.credential(idToken: token);
  }

  FirebaseAuth? _auth;
  FirebaseFirestore? _store;
  StreamSubscription<User?>? _authEvents;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _saveEvents;
  bool _disposed = false;
  String? _watchedUid, _seenRevision;
  static const deletionKey = 'rollrise.account.deleting.v1';
  static String _activationKey(String uid) => 'rollrise.account.activated.$uid';
  final _preferences = SharedPreferencesAsync();

  @override
  bool get signedIn => _auth?.currentUser != null;

  Future<void> _ready() async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    _auth ??= FirebaseAuth.instance;
    _store ??= FirebaseFirestore.instance;
  }

  DocumentReference<Map<String, dynamic>> _account(String uid) =>
      _store!.collection('players').doc(uid);
  DocumentReference<Map<String, dynamic>> _save(String uid) =>
      _account(uid).collection('progress').doc('current');

  Future<User> _user() async {
    await _ready();
    final user = _auth!.currentUser;
    if (user == null) throw PlatformException(code: 'signed_out');
    if (await _preferences.getString(deletionKey) == user.uid) {
      throw PlatformException(code: 'account_deleting');
    }
    // A server refresh detects a deleted/disabled account on another device;
    // stale cached credentials must not recreate its save.
    await user.getIdToken(true);
    if (_auth!.currentUser?.uid != user.uid) {
      throw PlatformException(code: 'account_changed');
    }
    return user;
  }

  Map<String, dynamic> _response(
    String uid,
    DocumentSnapshot<Map<String, dynamic>> doc, {
    bool conflict = false,
  }) {
    final data = doc.data();
    final modified = data?['updatedAt'];
    return {
      'account': uid,
      'conflict': conflict,
      if (doc.exists) 'snapshot': data?['snapshot'],
      if (doc.exists) 'revision': data?['revision'],
      if (modified is Timestamp)
        'savedAt': modified.toDate().toUtc().toIso8601String(),
    };
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on GoogleSignInException catch (error) {
      throw PlatformException(
        code: error.code == GoogleSignInExceptionCode.canceled
            ? 'cancelled'
            : 'unavailable',
      );
    } on FirebaseException catch (error) {
      if ([
        'user-disabled',
        'user-not-found',
        'invalid-user-token',
        'user-token-expired',
      ].contains(error.code)) {
        try {
          await _auth?.signOut();
        } catch (_) {
          /* The server session is already invalid. */
        }
      }
      throw PlatformException(
        code: switch (error.code) {
          'network-request-failed' ||
          'unavailable' ||
          'deadline-exceeded' => 'offline',
          'user-disabled' ||
          'user-not-found' ||
          'invalid-user-token' ||
          'user-token-expired' => 'signed_out',
          'web-context-cancelled' || 'canceled' => 'cancelled',
          'account-exists-with-different-credential' ||
          'user-mismatch' => 'account_changed',
          _ => 'unavailable',
        },
      );
    }
  }

  @override
  Future<Map<String, dynamic>> read() => _guard(() async {
    final user = await _user();
    final account = await _account(
      user.uid,
    ).get(const GetOptions(source: Source.server));
    if (!account.exists) {
      throw PlatformException(
        code: await _preferences.getBool(_activationKey(user.uid)) == true
            ? 'account_deleting'
            : 'unavailable',
      );
    }
    await _preferences.setBool(_activationKey(user.uid), true);
    final saved = await _save(
      user.uid,
    ).get(const GetOptions(source: Source.server));
    if (_auth!.currentUser?.uid != user.uid)
      throw PlatformException(code: 'account_changed');
    _seenRevision = saved.data()?['revision'] as String?;
    return _response(user.uid, saved);
  });

  @override
  Future<Map<String, dynamic>> write({
    required String account,
    required String snapshot,
    required String? revision,
  }) => _guard(() async {
    final user = await _user();
    if (user.uid != account) throw PlatformException(code: 'account_changed');
    final token = base64UrlEncode(
      List.generate(24, (_) => Random.secure().nextInt(256)),
    );
    final result = await _store!.runTransaction<Map<String, dynamic>>((
      transaction,
    ) async {
      final owner = await transaction.get(_account(user.uid));
      if (!owner.exists) throw PlatformException(code: 'account_deleting');
      final saved = await transaction.get(_save(user.uid));
      if (saved.data()?['revision'] != revision)
        return _response(user.uid, saved, conflict: true);
      transaction.set(_save(user.uid), {
        'schema': 1,
        'snapshot': snapshot,
        'revision': token,
        'baseRevision': revision,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return {'account': user.uid, 'snapshot': snapshot, 'revision': token};
    });
    if (_auth!.currentUser?.uid != user.uid)
      throw PlatformException(code: 'account_changed');
    _seenRevision = result['revision'] as String?;
    return result;
  });

  @override
  Future<void> signIn() => _guard(() async {
    await _ready();
    // No contacts, Drive or additional Google scopes are requested.
    final credential = _google
        ? await _auth!.signInWithCredential(await _googleCredential())
        : await _auth!.signInWithProvider(AppleAuthProvider());
    final user = credential.user;
    if (user == null) throw PlatformException(code: 'signed_out');
    if (await _preferences.getString(deletionKey) == user.uid) {
      throw PlatformException(code: 'account_deleting');
    }
    await _store!.runTransaction((transaction) async {
      final account = await transaction.get(_account(user.uid));
      if (!account.exists) {
        transaction.set(_account(user.uid), {
          'schema': 1,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    });
    await _preferences.setBool(_activationKey(user.uid), true);
  });

  @override
  Future<void> signOut() => _guard(() async {
    await _ready();
    await _auth!.signOut();
    if (_google && _googleInitialization != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Firebase is already signed out; local progress remains available.
      }
    }
  });

  @override
  Future<void> deleteAccount() => _guard(() async {
    await _ready();
    final user = _auth!.currentUser;
    if (user == null) throw PlatformException(code: 'signed_out');
    final credential = _google
        ? await user.reauthenticateWithCredential(await _googleCredential())
        : await user.reauthenticateWithProvider(AppleAuthProvider());
    if (_auth!.currentUser?.uid != user.uid)
      throw PlatformException(code: 'account_changed');
    final code = credential.additionalUserInfo?.authorizationCode;
    if (!_google && (code == null || code.isEmpty))
      throw PlatformException(code: 'unavailable');
    // Durable across restarts: an interrupted deletion must not re-upload
    // progress. Other devices stop uploads when their account marker is gone.
    await user.getIdToken(true);
    await _preferences.setString(deletionKey, user.uid);
    final batch = _store!.batch();
    batch.delete(_save(user.uid));
    batch.delete(_account(user.uid));
    await batch.commit();
    if (!_google) await _auth!.revokeTokenWithAuthorizationCode(code!);
    await user.delete();
    await _auth!.signOut();
    if (_google) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Account and cloud save have already been removed.
      }
    }
    await _preferences.remove(deletionKey);
    await _preferences.remove(_activationKey(user.uid));
  });

  @override
  void watch(VoidCallback onAccountChanged, {VoidCallback? onRemoteChanged}) {
    unawaited(() async {
      try {
        await _ready();
        if (_disposed) return;
        _authEvents = _auth!.authStateChanges().listen((user) {
          if (_disposed || user?.uid == _watchedUid) return;
          _watchedUid = user?.uid;
          _seenRevision = null;
          unawaited(_saveEvents?.cancel());
          _saveEvents = null;
          if (user != null) {
            _saveEvents = _save(user.uid).snapshots().listen((saved) {
              if (_disposed ||
                  saved.metadata.hasPendingWrites ||
                  saved.metadata.isFromCache)
                return;
              final revision = saved.data()?['revision'] as String?;
              if (revision == _seenRevision) return;
              _seenRevision = revision;
              onRemoteChanged?.call();
            }, onError: (_) => onRemoteChanged?.call());
          }
          onAccountChanged();
        }, onError: (_) => onAccountChanged());
      } catch (_) {
        if (!_disposed) onAccountChanged();
      }
    }());
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_authEvents?.cancel());
    unawaited(_saveEvents?.cancel());
  }
}
