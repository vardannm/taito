import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'onboarding.dart';
import 'profile.dart';
import 'progress_backup.dart';

import 'cloud_progress_transport.dart';
import 'firebase_progress_transport.dart';
export 'cloud_progress_transport.dart';

enum CloudProgressState {
  checking,
  syncing,
  pendingUpload,
  saved,
  offline,
  signedOut,
  restricted,
  unavailable,
  conflict,
  pendingRestore,
  accountChanged,
  invalidSave,
  localStorageError,
  deletionPending,
}

/// Pins a confirmation dialog to the two saves it actually displayed.
class CloudProgressChoice {
  const CloudProgressChoice(
    this.account,
    this.revision,
    this.device,
    this.cloud,
  );
  final String? account, revision, cloud;
  final String device;
}

class CloudProgress extends ChangeNotifier {
  CloudProgress(
    this.profile, {
    CloudProgressTransport? transport,
    bool? googleAccount,
  }) : transport = transport ?? FirebaseProgressTransport(),
       googleAccount =
           googleAccount ?? (defaultTargetPlatform == TargetPlatform.android);

  final bool googleAccount;
  String get providerName => googleAccount ? 'Google' : 'Apple';

  final PlayerProfile profile;
  final CloudProgressTransport transport;
  CloudProgressState state = CloudProgressState.checking;
  DateTime? savedAt;
  PlayerProfile? cloudProfile;
  String? _cloudSnapshot, _cloudRevision, _account;
  bool Function() canRestore = () => false;
  VoidCallback? onWillRestore;
  VoidCallback? onRestored;
  Timer? _debounce, _poll;
  Future<void>? _operation;
  bool _disposed = false, _applying = false, _started = false;
  bool _sessionBusy = false;
  bool _again = false;
  int _accountEpoch = 0;
  static const _boundAccountKey = 'rollrise.account.account.v1';
  static String _baseKey(String account) => 'rollrise.account.base.v1.$account';

  String get message => switch (state) {
    CloudProgressState.checking => 'Checking your account…',
    CloudProgressState.syncing => 'Saving progress to your account…',
    CloudProgressState.pendingUpload =>
      'Progress saved on this device. Waiting to sync with your account…',
    CloudProgressState.saved =>
      'Progress saved to your account. Continue on another ${googleAccount ? 'Android device' : 'iPhone or iPad'} using the same $providerName account.',
    CloudProgressState.offline =>
      'Progress is saved on this device. Sync will retry when a connection is available.',
    CloudProgressState.signedOut =>
      'Progress saves automatically on this device. Sign in with $providerName to back it up and continue on another device.',
    CloudProgressState.restricted =>
      'Account access is restricted on this device. Progress stays saved here.',
    CloudProgressState.unavailable =>
      'Account saves are temporarily unavailable. Progress stays saved on this device.',
    CloudProgressState.conflict =>
      'This device and your account have different progress. Choose the save to continue with. They will not be combined.',
    CloudProgressState.pendingRestore =>
      'New progress is ready in your account. Return to the game menu to load it safely.',
    CloudProgressState.accountChanged =>
      'Your signed-in account has changed. Choose which progress to use with this account.',
    CloudProgressState.invalidSave =>
      'The account save could not be read. Your device progress is unchanged. Try again later.',
    CloudProgressState.localStorageError =>
      'Device storage could not save progress. Neither cloud save was replaced. Keep a manual backup.',
    CloudProgressState.deletionPending =>
      'Account deletion has not finished. Cloud uploads are paused. Retry deletion to finish removing your account and cloud save.',
  };

  bool get choosing =>
      state == CloudProgressState.conflict ||
      state == CloudProgressState.accountChanged;
  bool get busy => _operation != null || _sessionBusy;
  CloudAccountTransport? get accountSession =>
      transport is CloudAccountTransport
      ? transport as CloudAccountTransport
      : null;
  bool get signedIn => accountSession?.signedIn ?? true;

  Future<void> signIn() => _sessionAction('signIn');
  Future<void> signOut() => _sessionAction('signOut');
  Future<void> deleteAccount() => _sessionAction('delete');

  Future<void> _sessionAction(String action) async {
    final session = accountSession;
    if (session == null || busy || _disposed) return;
    final oldAccount = _account;
    final previous = state;
    _sessionBusy = true;
    notifyListeners();
    try {
      if (action == 'signIn') {
        await session.signIn();
      } else if (action == 'signOut') {
        await session.signOut();
      } else {
        await session.deleteAccount();
        if (oldAccount != null) {
          await profile.storage.remove(_baseKey(oldAccount));
        }
        await profile.storage.remove(_boundAccountKey);
      }
      if (action != 'signIn') {
        _accountEpoch++;
        _account = _cloudSnapshot = _cloudRevision = null;
        cloudProfile = null;
        _set(CloudProgressState.signedOut);
      }
    } catch (error) {
      if (error is PlatformException && error.code == 'cancelled') {
        _set(previous);
      } else if (action == 'delete') {
        _set(CloudProgressState.deletionPending);
      } else {
        _failure(error);
      }
    } finally {
      _sessionBusy = false;
      if (!_disposed) notifyListeners();
    }
    if (!_disposed && state != CloudProgressState.deletionPending) await sync();
  }

  CloudProgressChoice get choice => CloudProgressChoice(
    _account,
    _cloudRevision,
    snapshot(profile),
    _cloudSnapshot,
  );

  void start() {
    if (_started || _disposed) return;
    _started = true;
    profile.onProgressSaved = schedule;
    transport.watch(() {
      _accountEpoch++;
      _cloudSnapshot = _cloudRevision = _account = null;
      cloudProfile = null;
      unawaited(sync());
    }, onRemoteChanged: () => unawaited(sync()));
    _poll = Timer.periodic(
      const Duration(minutes: 5),
      (_) => unawaited(sync()),
    );
    unawaited(sync());
  }

  void schedule() {
    if (_applying || _disposed) return;
    if (state == CloudProgressState.saved)
      _set(CloudProgressState.pendingUpload);
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () => unawaited(sync()));
  }

  Future<void> sync() {
    if (_disposed) return Future.value();
    if (state == CloudProgressState.deletionPending) return Future.value();
    if (_sessionBusy) {
      _again = true;
      return Future.value();
    }
    final active = _operation;
    if (active != null) {
      _again = true;
      return active;
    }
    final completer = Completer<void>();
    _operation = completer.future;
    unawaited(() async {
      try {
        do {
          _again = false;
          await _syncOnce();
        } while (_again && !_disposed);
      } finally {
        _operation = null;
        completer.complete();
        if (!_disposed) notifyListeners();
      }
    }());
    return completer.future;
  }

  void _set(CloudProgressState next) {
    if (_disposed) return;
    state = next;
    notifyListeners();
  }

  Future<void> _syncOnce() async {
    final epoch = _accountEpoch;
    try {
      if (!profile.available || profile.unlimitedCoins) {
        _set(CloudProgressState.localStorageError);
        return;
      }
      // Keep unresolved choices visible while checking for newer server data.
      if (!choosing) _set(CloudProgressState.checking);
      final remote = await transport.read();
      if (_disposed || epoch != _accountEpoch) return;
      if (!_accept(remote)) return;
      final account = _account!;
      final previousAccount = await profile.storage.getString(_boundAccountKey);
      if (_disposed || epoch != _accountEpoch) return;
      if (previousAccount != null && previousAccount != account) {
        _set(CloudProgressState.accountChanged);
        return;
      }
      if (previousAccount == null) {
        await profile.storage.setString(_boundAccountKey, account);
      }
      final local = snapshot(profile);
      final base = await profile.storage.getString(_baseKey(account));
      if (_disposed || epoch != _accountEpoch) return;
      if (_cloudSnapshot == local) {
        await _remember(account, local);
        _set(CloudProgressState.saved);
      } else if (_cloudSnapshot == null) {
        // A new cloud account/save starts with the player's existing local data.
        await _upload(local, epoch);
      } else if (base == _cloudSnapshot) {
        await _upload(local, epoch);
      } else if (base == local || (base == null && !hasProgress(profile))) {
        if (canRestore()) {
          await _restore(_cloudSnapshot!, epoch);
        } else {
          _set(CloudProgressState.pendingRestore);
        }
      } else {
        _set(CloudProgressState.conflict);
      }
    } catch (error) {
      if (epoch == _accountEpoch && !_disposed) _failure(error);
    }
  }

  void _failure(Object error) => _set(switch (error) {
    PlatformException(code: 'signed_out') => CloudProgressState.signedOut,
    PlatformException(code: 'restricted') => CloudProgressState.restricted,
    PlatformException(code: 'offline') => CloudProgressState.offline,
    PlatformException(code: 'account_deleting') =>
      CloudProgressState.deletionPending,
    _ => CloudProgressState.unavailable,
  });

  bool _accept(Map<String, dynamic> remote) {
    final account = remote['account'];
    final raw = remote['snapshot'];
    final revision = remote['revision'];
    if (account is! String ||
        account.isEmpty ||
        (raw != null &&
            (raw is! String || revision is! String || revision.isEmpty))) {
      _set(CloudProgressState.invalidSave);
      return false;
    }
    _account = account;
    _cloudRevision = revision as String?;
    _cloudSnapshot = null;
    cloudProfile = null;
    if (raw != null) {
      try {
        cloudProfile = ProgressBackup.decode(raw as String, testEconomy: false);
        _cloudSnapshot = snapshot(cloudProfile!);
      } catch (_) {
        _set(CloudProgressState.invalidSave);
        return false;
      }
    }
    savedAt = DateTime.tryParse(remote['savedAt'] as String? ?? '');
    return true;
  }

  Future<void> _remember(String account, String value) async {
    await profile.storage.setString(_baseKey(account), value);
    await profile.storage.setString(_boundAccountKey, account);
  }

  Future<void> _upload(String value, int epoch) async {
    // Reject a damaged local snapshot before it can replace a healthy save.
    ProgressBackup.decode(value, testEconomy: false);
    _set(CloudProgressState.syncing);
    final account = _account!;
    final remote = await transport.write(
      account: account,
      snapshot: value,
      revision: _cloudRevision,
    );
    if (_disposed || epoch != _accountEpoch) return;
    if (!_accept(remote)) return;
    if (_account != account) {
      _set(CloudProgressState.accountChanged);
      return;
    }
    if (_cloudSnapshot != value) {
      _set(CloudProgressState.conflict);
      return;
    }
    await _remember(account, value);
    // Purchases made while the request was in flight need another save.
    if (snapshot(profile) != value) _again = true;
    _set(CloudProgressState.saved);
  }

  Future<void> _restore(String value, int epoch) async {
    if (!canRestore()) {
      _set(CloudProgressState.pendingRestore);
      return;
    }
    final before = snapshot(profile);
    final account = _account!;
    // Keep a recovery copy before replacing the local save, including on a
    // fresh install. It is never exported or sent to analytics.
    await profile.storage.setString(
      'rollrise.account.previous-device.v1',
      before,
    );
    if (_disposed || epoch != _accountEpoch) return;
    if (!canRestore()) {
      _set(CloudProgressState.pendingRestore);
      return;
    }
    if (snapshot(profile) != before) {
      _again = true;
      return;
    }
    _applying = true;
    try {
      onWillRestore?.call();
      await ProgressBackup.restore(
        profile,
        ProgressBackup.decode(value, testEconomy: false),
      );
      if (_disposed || epoch != _accountEpoch) return;
      await _remember(account, value);
      if (snapshot(profile) != value) _again = true;
      _set(CloudProgressState.saved);
    } catch (_) {
      _set(CloudProgressState.localStorageError);
    } finally {
      _applying = false;
      if (!_disposed) onRestored?.call();
    }
  }

  /// Explicit conflict choices still use compare-and-save; a third device can
  /// cause another conflict instead of being silently overwritten.
  Future<void> chooseDevice({CloudProgressChoice? expected}) =>
      _choose(useCloud: false, expected: expected);
  Future<void> chooseCloud({CloudProgressChoice? expected}) =>
      _choose(useCloud: true, expected: expected);

  Future<void> _choose({
    required bool useCloud,
    CloudProgressChoice? expected,
  }) async {
    if (_disposed || busy || !choosing || _account == null) return;
    if (expected != null &&
        (expected.account != _account ||
            expected.revision != _cloudRevision ||
            expected.device != snapshot(profile) ||
            expected.cloud != _cloudSnapshot)) {
      _set(
        expected.account == _account
            ? CloudProgressState.conflict
            : CloudProgressState.accountChanged,
      );
      return;
    }
    if (!canRestore()) {
      _set(CloudProgressState.pendingRestore);
      return;
    }
    final epoch = _accountEpoch;
    final account = _account;
    final revision = _cloudRevision;
    final chosen = _cloudSnapshot;
    final localAtChoice = snapshot(profile);
    final completer = Completer<void>();
    _operation = completer.future;
    notifyListeners();
    try {
      if (useCloud && chosen != null) {
        // Re-read before replacing local progress. The choice preview must
        // match both the account and the revision the player saw.
        final latest = await transport.read();
        if (_disposed || epoch != _accountEpoch) return;
        if (!_accept(latest)) return;
        if (_account != account ||
            _cloudRevision != revision ||
            snapshot(profile) != localAtChoice) {
          _set(CloudProgressState.conflict);
          return;
        }
        await _restore(chosen, epoch);
      } else if (!useCloud) {
        if (chosen != null) {
          await profile.storage.setString(
            'rollrise.account.previous-cloud.v1',
            chosen,
          );
        }
        await _upload(snapshot(profile), epoch);
      }
    } catch (error) {
      _failure(error);
    } finally {
      _operation = null;
      completer.complete();
      if (!_disposed) notifyListeners();
      if (_again && !_disposed) unawaited(sync());
    }
  }

  static bool hasProgress(PlayerProfile p) =>
      p.wallet > 0 ||
      p.runs + p.infiniteRuns + p.mergeRuns > 0 ||
      p.levelRecords.isNotEmpty ||
      p.dailyRecords.isNotEmpty ||
      p.ownedBalls.length > 1 ||
      p.ownedPlatforms.length > 1 ||
      p.survivalUpgrades.values.any((n) => n > 0) ||
      p.tutorialSeen ||
      p.tutorial.step != TutorialStep.controls;

  /// Stable bytes are essential: timestamps or map/set order must not create
  /// false conflicts or upload the same save repeatedly.
  static String snapshot(PlayerProfile profile) {
    final data =
        jsonDecode(ProgressBackup.encode(profile)) as Map<String, dynamic>;
    data.remove('createdAt');
    (data['survivalUpgrades'] as Map).removeWhere((key, value) => value == 0);
    for (final key in ['balls', 'platforms', 'achievements']) {
      (data[key] as List).sort((a, b) => (a as String).compareTo(b as String));
    }
    Object? canonical(Object? value) {
      if (value is Map) {
        return {
          for (final key in value.keys.cast<String>().toList()..sort())
            key: canonical(value[key]),
        };
      }
      if (value is List) return value.map(canonical).toList();
      return value;
    }

    return jsonEncode(canonical(data));
  }

  @override
  void dispose() {
    _disposed = true;
    profile.onProgressSaved = null;
    _debounce?.cancel();
    _poll?.cancel();
    transport.dispose();
    super.dispose();
  }
}
