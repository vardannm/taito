import 'package:balance_arcade/account_progress_panel.dart';
import 'package:balance_arcade/cloud_progress.dart';
import 'package:balance_arcade/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'cloud_progress_test.dart' show FakeCloud;

class FakeAppleAccount extends FakeCloud implements CloudAccountTransport {
  @override
  bool signedIn = false;
  PlatformException? signInError, deletionError;
  int signIns = 0, deletions = 0;

  @override
  Future<Map<String, dynamic>> read() async {
    if (!signedIn) throw PlatformException(code: 'signed_out');
    return super.read();
  }

  @override
  Future<void> signIn() async {
    signIns++;
    if (signInError != null) throw signInError!;
    signedIn = true;
    accountChanged?.call();
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
    accountChanged?.call();
  }

  @override
  Future<void> deleteAccount() async {
    deletions++;
    if (deletionError != null) throw deletionError!;
    value = null;
    signedIn = false;
    accountChanged?.call();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );
  CloudProgress connect(PlayerProfile profile, FakeAppleAccount account) {
    final sync = CloudProgress(
      profile,
      transport: account,
      googleAccount: false,
    )..canRestore = () => true;
    addTearDown(sync.dispose);
    return sync;
  }

  test('guest progress stays local until an explicit Apple sign-in', () async {
    final profile = PlayerProfile()..wallet = 50;
    final account = FakeAppleAccount();
    final sync = connect(profile, account);
    await sync.sync();
    expect(sync.state, CloudProgressState.signedOut);
    expect(account.writes, 0);
    await sync.signIn();
    expect(account.signIns, 1);
    expect(sync.state, CloudProgressState.saved);
    expect(account.writes, 1);
    expect(profile.wallet, 50);
  });

  test('cancelling Apple sign-in leaves guest progress unchanged', () async {
    final profile = PlayerProfile()..wallet = 30;
    final account = FakeAppleAccount()
      ..signInError = PlatformException(code: 'cancelled');
    final sync = connect(profile, account);
    await sync.sync();
    await sync.signIn();
    expect(sync.state, CloudProgressState.signedOut);
    expect(profile.wallet, 30);
    expect(account.writes, 0);
  });

  test('sign-out keeps the device save and stops account uploads', () async {
    final profile = PlayerProfile()..wallet = 70;
    final account = FakeAppleAccount();
    final sync = connect(profile, account);
    await sync.signIn();
    await sync.signOut();
    profile.wallet = 82;
    await sync.sync();
    expect(sync.signedIn, isFalse);
    expect(sync.state, CloudProgressState.signedOut);
    expect(profile.wallet, 82);
    expect(account.writes, 1);
  });

  test(
    'a different Apple account requires a choice before receiving guest progress',
    () async {
      final profile = PlayerProfile()..wallet = 70;
      final account = FakeAppleAccount();
      final sync = connect(profile, account);
      await sync.signIn();
      await sync.signOut();
      account.account = 'account-b';
      account.value = null;
      await sync.signIn();
      expect(sync.state, CloudProgressState.accountChanged);
      expect(account.writes, 1);
      await sync.chooseDevice();
      expect(account.writes, 2);
      expect(sync.state, CloudProgressState.saved);
    },
  );

  test(
    'account deletion clears sync identity and preserves the local game',
    () async {
      final profile = PlayerProfile()..wallet = 19;
      final account = FakeAppleAccount();
      final sync = connect(profile, account);
      await sync.signIn();
      await sync.deleteAccount();
      expect(account.deletions, 1);
      expect(account.value, isNull);
      expect(sync.state, CloudProgressState.signedOut);
      expect(profile.wallet, 19);
      expect(
        await profile.storage.getString('rollrise.account.account.v1'),
        isNull,
      );
      expect(
        await profile.storage.getString('rollrise.account.base.v1.account-a'),
        isNull,
      );
    },
  );

  test(
    'an interrupted deletion pauses uploads until deletion is retried',
    () async {
      final profile = PlayerProfile()..wallet = 19;
      final account = FakeAppleAccount();
      final sync = connect(profile, account);
      await sync.signIn();
      account.deletionError = PlatformException(code: 'offline');
      await sync.deleteAccount();
      expect(sync.state, CloudProgressState.deletionPending);
      profile.wallet = 50;
      await sync.sync();
      expect(account.writes, 1);
      account.deletionError = null;
      await sync.deleteAccount();
      expect(sync.state, CloudProgressState.signedOut);
      expect(profile.wallet, 50);
    },
  );

  test(
    'a pending deletion on another device cannot recreate a cloud save',
    () async {
      final profile = PlayerProfile()..wallet = 19;
      final account = FakeAppleAccount()
        ..signedIn = true
        ..error = PlatformException(code: 'account_deleting');
      final sync = connect(profile, account);
      await sync.sync();
      expect(sync.state, CloudProgressState.deletionPending);
      expect(account.writes, 0);
    },
  );

  for (final google in [false, true]) {
    testWidgets(
      '${google ? 'Google' : 'Apple'} sign-in is explicit and sign-out leaves local progress',
      (tester) async {
        final profile = PlayerProfile()..wallet = 10;
        final account = FakeAppleAccount();
        final sync = CloudProgress(
          profile,
          transport: account,
          googleAccount: google,
        )..canRestore = () => true;
        addTearDown(sync.dispose);
        final provider = google ? 'Google' : 'Apple';
        await sync.sync();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: AccountProgressPanel(
                  sync: sync,
                  manualBackup: const Text('COPY BACKUP'),
                ),
              ),
            ),
          ),
        );
        expect(find.text('Sign in with $provider'), findsOneWidget);
        await tester.tap(find.text('Sign in with $provider'));
        await tester.pumpAndSettle();
        expect(find.text('Sign in with $provider'), findsNothing);
        expect(find.text('SIGN OUT'), findsOneWidget);
        await tester.tap(find.text('SIGN OUT'));
        await tester.pumpAndSettle();
        expect(find.text('Sign in with $provider'), findsOneWidget);
        expect(profile.wallet, 10);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('account deletion requires an explicit confirmation', (
    tester,
  ) async {
    final profile = PlayerProfile()..wallet = 10;
    final account = FakeAppleAccount();
    final sync = connect(profile, account);
    await sync.signIn();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccountProgressPanel(
              sync: sync,
              manualBackup: const Text('COPY BACKUP'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('DELETE ACCOUNT'));
    await tester.pumpAndSettle();
    expect(find.text('Delete your game account?'), findsOneWidget);
    await tester.tap(find.text('CANCEL'));
    await tester.pumpAndSettle();
    expect(account.deletions, 0);
    expect(sync.signedIn, isTrue);
    await tester.tap(find.text('DELETE ACCOUNT'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('DELETE ACCOUNT'),
      ),
    );
    await tester.pumpAndSettle();
    expect(account.deletions, 1);
    expect(profile.wallet, 10);
    await tester.pumpWidget(const SizedBox());
  });
}
