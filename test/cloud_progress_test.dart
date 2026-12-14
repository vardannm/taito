import 'dart:async';
import 'dart:convert';

import 'package:balance_arcade/cloud_progress.dart';
import 'package:balance_arcade/account_progress_panel.dart';
import 'package:balance_arcade/main.dart';
import 'package:balance_arcade/profile.dart';
import 'package:balance_arcade/progress_backup.dart';
import 'package:balance_arcade/onboarding.dart';
import 'package:balance_arcade/ball_cosmetics.dart';
import 'package:balance_arcade/game.dart';
import 'package:balance_arcade/rewards.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class FakeCloud implements CloudProgressTransport {
  String account = 'account-a';
  String? value;
  int version = 0, writes = 0, reads = 0;
  PlatformException? error;
  void Function()? beforeWrite, accountChanged;
  Future<void>? readGate;

  void external(PlayerProfile profile) {
    value = CloudProgress.snapshot(profile);
    version++;
  }

  Map<String, dynamic> response({bool conflict = false}) => {
    'account': account,
    'conflict': conflict,
    if (value != null) 'snapshot': value,
    if (value != null) 'revision': '$version',
    if (value != null) 'savedAt': '2026-11-23T12:00:00Z',
  };

  @override
  Future<Map<String, dynamic>> read() async {
    reads++;
    final gate = readGate;
    readGate = null;
    await gate;
    if (error != null) throw error!;
    return response();
  }

  @override
  Future<Map<String, dynamic>> write({
    required String account,
    required String snapshot,
    required String? revision,
  }) async {
    writes++;
    final callback = beforeWrite;
    beforeWrite = null;
    callback?.call();
    if (error != null) throw error!;
    if (account != this.account)
      throw PlatformException(code: 'account_changed');
    if (revision != (value == null ? null : '$version')) {
      return response(conflict: true);
    }
    value = snapshot;
    version++;
    return response();
  }

  @override
  void watch(VoidCallback changed, {VoidCallback? onRemoteChanged}) =>
      accountChanged = changed;
  @override
  void dispose() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(
    () => SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty(),
  );

  CloudProgress connect(PlayerProfile profile, FakeCloud cloud) {
    final sync = CloudProgress(profile, transport: cloud)
      ..canRestore = () => true;
    addTearDown(sync.dispose);
    return sync;
  }

  test('existing device progress seeds an empty private cloud save', () async {
    final profile = PlayerProfile()..wallet = 80;
    final cloud = FakeCloud();
    final sync = connect(profile, cloud);
    await sync.sync();
    expect(cloud.writes, 1);
    expect(ProgressBackup.decode(cloud.value!, testEconomy: false).wallet, 80);
    expect(sync.state, CloudProgressState.saved);
    expect(sync.savedAt, DateTime.utc(2026, 11, 23, 12));
    await sync.sync();
    expect(cloud.writes, 1, reason: 'Unchanged saves do not upload again.');
  });

  test(
    'a new install restores progress, purchases, claims and audio settings',
    () async {
      final saved = PlayerProfile()
        ..wallet = 123
        ..soundVolume = .3
        ..musicVolume = .6
        ..classicLevel = 3
        ..tutorialSeen = true;
      saved.ownedBalls.add(BallCosmetic.steel);
      saved.levelRecords['twoFinger:1'] = const LevelRecord(starMask: 15);
      final cloud = FakeCloud()..external(saved);
      final profile = PlayerProfile();
      final sync = connect(profile, cloud);
      await sync.sync();
      expect(sync.state, CloudProgressState.saved);
      expect(profile.wallet, 123);
      expect(profile.ownedBalls, contains(BallCosmetic.steel));
      expect(profile.levelRecords['twoFinger:1']!.starMask, 15);
      expect(profile.tutorialSeen, isTrue);
      final reloaded = PlayerProfile();
      await reloaded.load();
      expect(reloaded.wallet, 123);
      expect(reloaded.musicVolume, .6);
      expect(reloaded.soundVolume, .3);
      expect(cloud.writes, 0);
    },
  );

  test(
    'first-use control preferences do not prevent restoring an existing save',
    () async {
      final profile = PlayerProfile()..controlMode = ControlMode.oneFinger;
      final cloud = FakeCloud()..external(PlayerProfile()..wallet = 7);
      await connect(profile, cloud).sync();
      expect(profile.wallet, 7);
      expect(cloud.writes, 0);
    },
  );

  for (final (code, state) in [
    ('signed_out', CloudProgressState.signedOut),
    ('offline', CloudProgressState.offline),
    ('restricted', CloudProgressState.restricted),
    ('unavailable', CloudProgressState.unavailable),
  ]) {
    test('$code keeps local progress without uploading defaults', () async {
      final profile = PlayerProfile()..wallet = 91;
      final cloud = FakeCloud()..error = PlatformException(code: code);
      final sync = connect(profile, cloud);
      await sync.sync();
      expect(sync.state, state);
      expect(profile.wallet, 91);
      expect(cloud.writes, 0);
    });
  }

  test('offline changes retry when the connection returns', () async {
    final profile = PlayerProfile()..wallet = 5;
    final cloud = FakeCloud();
    final sync = connect(profile, cloud);
    await sync.sync();
    cloud.error = PlatformException(code: 'offline');
    profile.wallet = 8;
    await sync.sync();
    expect(sync.state, CloudProgressState.offline);
    cloud.error = null;
    await sync.sync();
    expect(sync.state, CloudProgressState.saved);
    expect(ProgressBackup.decode(cloud.value!, testEconomy: false).wallet, 8);
  });

  test(
    'a purchase uploads the lower wallet instead of taking the largest balance',
    () async {
      final profile = PlayerProfile()..wallet = 200;
      final cloud = FakeCloud();
      final sync = connect(profile, cloud);
      await sync.sync();
      profile.wallet = 50;
      profile.ownedBalls.add(BallCosmetic.steel);
      await sync.sync();
      final saved = ProgressBackup.decode(cloud.value!, testEconomy: false);
      expect(saved.wallet, 50);
      expect(saved.ownedBalls, contains(BallCosmetic.steel));
    },
  );

  test('unchanged local progress accepts newer cloud progress', () async {
    final profile = PlayerProfile()..wallet = 20;
    final cloud = FakeCloud();
    final sync = connect(profile, cloud);
    await sync.sync();
    cloud.external(PlayerProfile()..wallet = 70);
    await sync.sync();
    expect(profile.wallet, 70);
    expect(cloud.writes, 1);
    expect(sync.state, CloudProgressState.saved);
  });

  test(
    'two offline branches preserve both saves and require a choice',
    () async {
      final profile = PlayerProfile()..wallet = 20;
      final cloud = FakeCloud();
      final sync = connect(profile, cloud);
      await sync.sync();
      profile.wallet = 5;
      cloud.external(PlayerProfile()..wallet = 90);
      await sync.sync();
      expect(sync.state, CloudProgressState.conflict);
      expect(profile.wallet, 5);
      expect(sync.cloudProfile!.wallet, 90);
      expect(cloud.writes, 1);
      await sync.chooseCloud();
      expect(profile.wallet, 90);
      final previous = await profile.storage.getString(
        'rollrise.account.previous-device.v1',
      );
      expect(ProgressBackup.decode(previous!, testEconomy: false).wallet, 5);
      expect(sync.state, CloudProgressState.saved);
    },
  );

  test(
    'first install with existing local progress never silently chooses a save',
    () async {
      final profile = PlayerProfile()..wallet = 12;
      final cloud = FakeCloud()..external(PlayerProfile()..wallet = 9);
      final sync = connect(profile, cloud);
      await sync.sync();
      expect(sync.state, CloudProgressState.conflict);
      await sync.chooseDevice();
      expect(sync.state, CloudProgressState.saved);
      expect(profile.wallet, 12);
      expect(
        ProgressBackup.decode(cloud.value!, testEconomy: false).wallet,
        12,
      );
      final previous = await profile.storage.getString(
        'rollrise.account.previous-cloud.v1',
      );
      expect(ProgressBackup.decode(previous!, testEconomy: false).wallet, 9);
    },
  );

  test(
    'server compare-and-save catches a third-device update during upload',
    () async {
      final profile = PlayerProfile()..wallet = 10;
      final cloud = FakeCloud();
      final sync = connect(profile, cloud);
      await sync.sync();
      profile.wallet = 8;
      cloud.beforeWrite = () => cloud.external(PlayerProfile()..wallet = 30);
      await sync.sync();
      expect(sync.state, CloudProgressState.conflict);
      expect(profile.wallet, 8);
      expect(sync.cloudProfile!.wallet, 30);
    },
  );

  test('an explicit choice also respects a newer server revision', () async {
    final profile = PlayerProfile()..wallet = 4;
    final cloud = FakeCloud()..external(PlayerProfile()..wallet = 7);
    final sync = connect(profile, cloud);
    await sync.sync();
    cloud.beforeWrite = () => cloud.external(PlayerProfile()..wallet = 11);
    await sync.chooseDevice();
    expect(sync.state, CloudProgressState.conflict);
    expect(profile.wallet, 4);
    expect(sync.cloudProfile!.wallet, 11);
  });

  test(
    'a cloud choice revalidates the preview before replacing local progress',
    () async {
      final profile = PlayerProfile()..wallet = 4;
      final cloud = FakeCloud()..external(PlayerProfile()..wallet = 7);
      final sync = connect(profile, cloud);
      await sync.sync();
      cloud.external(PlayerProfile()..wallet = 11);
      await sync.chooseCloud();
      expect(sync.state, CloudProgressState.conflict);
      expect(profile.wallet, 4);
      expect(sync.cloudProfile!.wallet, 11);
    },
  );

  test('purchases made during upload are not lost', () async {
    final profile = PlayerProfile()..wallet = 40;
    final cloud = FakeCloud();
    final sync = connect(profile, cloud);
    cloud.beforeWrite = () => profile.wallet = 12;
    await sync.sync();
    expect(cloud.writes, 2);
    expect(ProgressBackup.decode(cloud.value!, testEconomy: false).wallet, 12);
    expect(sync.state, CloudProgressState.saved);
  });

  test('simultaneous identical saves do not create a conflict', () async {
    final profile = PlayerProfile()..wallet = 10;
    final cloud = FakeCloud();
    final sync = connect(profile, cloud);
    cloud.beforeWrite = () => cloud.external(profile);
    await sync.sync();
    expect(sync.state, CloudProgressState.saved);
    expect(profile.wallet, 10);
  });

  test('confirmation is pinned to the saves that were previewed', () async {
    final profile = PlayerProfile()..wallet = 4;
    final cloud = FakeCloud()..external(PlayerProfile()..wallet = 7);
    final sync = connect(profile, cloud);
    await sync.sync();
    final preview = sync.choice;
    cloud.external(PlayerProfile()..wallet = 11);
    await sync.sync();
    await sync.chooseCloud(expected: preview);
    expect(profile.wallet, 4);
    expect(sync.state, CloudProgressState.conflict);
    expect(cloud.writes, 0);
  });

  test(
    'local changes while a confirmation is open invalidate that preview',
    () async {
      final profile = PlayerProfile()..wallet = 4;
      final cloud = FakeCloud()..external(PlayerProfile()..wallet = 7);
      final sync = connect(profile, cloud);
      await sync.sync();
      final preview = sync.choice;
      profile.wallet = 20;
      await sync.chooseDevice(expected: preview);
      expect(profile.wallet, 20);
      expect(cloud.writes, 0);
      expect(sync.state, CloudProgressState.conflict);
    },
  );

  test(
    'a damaged local snapshot cannot replace a healthy cloud save',
    () async {
      final profile = PlayerProfile()..wallet = 4;
      final cloud = FakeCloud();
      final sync = connect(profile, cloud);
      await sync.sync();
      final saved = cloud.value;
      profile.ownedBalls.clear();
      await sync.sync();
      expect(cloud.value, saved);
      expect(cloud.writes, 1);
    },
  );

  test(
    'account notifications invalidate an in-flight fetch and recheck the account',
    () async {
      final profile = PlayerProfile()..wallet = 4;
      final cloud = FakeCloud();
      final sync = connect(profile, cloud);
      await sync.sync();
      final gate = Completer<void>();
      cloud.readGate = gate.future;
      sync.start();
      final done = sync.sync();
      cloud.account = 'account-b';
      cloud.external(PlayerProfile()..wallet = 30);
      cloud.accountChanged!();
      gate.complete();
      await done;
      expect(sync.state, CloudProgressState.accountChanged);
      expect(profile.wallet, 4);
      expect(cloud.writes, 1);
    },
  );

  test(
    'cloud progress waits for the menu rather than replacing a live run',
    () async {
      final profile = PlayerProfile();
      final cloud = FakeCloud()..external(PlayerProfile()..wallet = 60);
      final sync = connect(profile, cloud)..canRestore = () => false;
      await sync.sync();
      expect(sync.state, CloudProgressState.pendingRestore);
      expect(profile.wallet, 0);
      sync.canRestore = () => true;
      await sync.sync();
      expect(profile.wallet, 60);
      expect(sync.state, CloudProgressState.saved);
    },
  );

  test(
    'an Apple Account change never uploads the previous account automatically',
    () async {
      final profile = PlayerProfile()..wallet = 88;
      final cloud = FakeCloud();
      final sync = connect(profile, cloud);
      await sync.sync();
      cloud.account = 'account-b';
      cloud.value = null;
      await sync.sync();
      expect(sync.state, CloudProgressState.accountChanged);
      expect(cloud.writes, 1);
      expect(profile.wallet, 88);
      await sync.chooseDevice();
      expect(cloud.writes, 2);
      expect(sync.state, CloudProgressState.saved);
      expect(
        await profile.storage.getString('rollrise.account.account.v1'),
        'account-b',
      );
    },
  );

  test('an account with a cloud save supports an explicit restore', () async {
    final profile = PlayerProfile()..wallet = 88;
    final cloud = FakeCloud();
    final sync = connect(profile, cloud);
    await sync.sync();
    cloud.account = 'account-b';
    cloud.external(PlayerProfile()..wallet = 3);
    await sync.sync();
    expect(sync.state, CloudProgressState.accountChanged);
    await sync.chooseCloud();
    expect(profile.wallet, 3);
    expect(sync.state, CloudProgressState.saved);
  });

  for (final raw in [
    'broken JSON',
    '{"format":"gilt-progress","version":999}',
  ]) {
    test(
      'invalid or newer-format cloud saves are never overwritten: $raw',
      () async {
        final profile = PlayerProfile()..wallet = 8;
        final cloud = FakeCloud()..value = raw;
        final sync = connect(profile, cloud);
        await sync.sync();
        expect(sync.state, CloudProgressState.invalidSave);
        expect(profile.wallet, 8);
        expect(cloud.writes, 0);
      },
    );
  }

  test(
    'failed local storage and test economies never upload progress',
    () async {
      final cloud = FakeCloud();
      await connect(PlayerProfile()..available = false, cloud).sync();
      await connect(PlayerProfile(unlimitedCoins: true), cloud).sync();
      expect(cloud.reads, 0);
      expect(cloud.writes, 0);
    },
  );

  test('snapshots ignore export dates and normalize collection order', () {
    final a = PlayerProfile(), b = PlayerProfile();
    a.ownedBalls.addAll([BallCosmetic.steel, BallCosmetic.values.last]);
    b.ownedBalls.addAll([BallCosmetic.values.last, BallCosmetic.steel]);
    expect(CloudProgress.snapshot(a), CloudProgress.snapshot(b));
    expect(
      CloudProgress.snapshot(
        ProgressBackup.decode(CloudProgress.snapshot(a), testEconomy: false),
      ),
      CloudProgress.snapshot(a),
      reason:
          'Saving and reading the same snapshot must not create a conflict.',
    );
    expect(jsonDecode(CloudProgress.snapshot(a)), isNot(contains('createdAt')));
  });

  test('older manual backups remain supported with default audio levels', () {
    final raw =
        jsonDecode(ProgressBackup.encode(PlayerProfile()))
            as Map<String, dynamic>;
    raw.remove('soundVolume');
    raw.remove('musicVolume');
    final restored = ProgressBackup.decode(jsonEncode(raw), testEconomy: false);
    expect(restored.soundVolume, 1);
    expect(restored.musicVolume, 1);
  });

  testWidgets('cloud status is primary; manual copy/paste is collapsed', (
    tester,
  ) async {
    final cloud = FakeCloud();
    final sync = connect(PlayerProfile()..wallet = 10, cloud);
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
    expect(find.text('${sync.providerName} account saves'), findsOneWidget);
    expect(find.text(sync.message), findsOneWidget);
    expect(find.text('COPY BACKUP'), findsNothing);
    await tester.tap(find.text('Manual backup'));
    await tester.pumpAndSettle();
    expect(find.text('COPY BACKUP'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a restored cloud save rebuilds the waiting board without stale tutorial state',
    (tester) async {
      final profile = PlayerProfile()
        ..sound = false
        ..music = false;
      final cloud = FakeCloud()
        ..external(
          PlayerProfile()
            ..wallet = 76
            ..tutorialSeen = true,
        );
      final sync = CloudProgress(profile, transport: cloud);
      await tester.pumpWidget(ArcadeApp(profile: profile, cloudProgress: sync));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(profile.wallet, 76);
      expect(profile.tutorial.step, TutorialStep.completed);
      expect(
        tester.widget<PivotBoard>(find.byType(PivotBoard)).game.waitingForInput,
        isTrue,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'conflict confirmation can be cancelled without replacing either save',
    (tester) async {
      final profile = PlayerProfile()..wallet = 15;
      final cloud = FakeCloud()..external(PlayerProfile()..wallet = 30);
      final sync = connect(profile, cloud);
      await sync.sync();
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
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
      await tester.tap(find.text('USE ACCOUNT SAVE'));
      await tester.pumpAndSettle();
      expect(find.text('Use the account save?'), findsOneWidget);
      await tester.tap(find.text('CANCEL'));
      await tester.pumpAndSettle();
      expect(profile.wallet, 15);
      expect(sync.cloudProfile!.wallet, 30);
      expect(cloud.writes, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
