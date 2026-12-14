import 'package:flutter/material.dart';

import 'cloud_progress.dart';
import 'profile.dart';
import 'ui_audio.dart';

class AccountProgressPanel extends StatelessWidget {
  const AccountProgressPanel({
    super.key,
    required this.sync,
    required this.manualBackup,
  });
  final CloudProgress sync;
  final Widget manualBackup;

  String summary(PlayerProfile profile) =>
      '${profile.totalStars} stars · ${profile.wallet} coins · Level ${profile.classicLevel}';

  Future<void> choose(BuildContext context, {required bool cloud}) async {
    final source = cloud ? sync.cloudProfile : sync.profile;
    if (source == null) return;
    final choice = sync.choice;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          cloud ? 'Use the account save?' : 'Use this device’s save?',
        ),
        content: Text(
          '${summary(source)}\n\n'
          'This becomes your progress on this device and in your account. '
          'The other save will be replaced, and coins will not be combined.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('USE THIS SAVE'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      if (cloud) {
        await sync.chooseCloud(expected: choice);
      } else {
        await sync.chooseDevice(expected: choice);
      }
    }
  }

  Future<void> deleteAccount(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your game account?'),
        content: Text(
          'This permanently deletes your Rollrise account and its cloud save. '
          'Progress stored on this device stays here. ${sync.providerName} will ask you to confirm your identity.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('DELETE ACCOUNT'),
          ),
        ],
      ),
    );
    if (confirmed == true) await sync.deleteAccount();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: sync,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              sync.state == CloudProgressState.saved
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_outlined,
            ),
            const SizedBox(width: 10),
            Text(
              '${sync.providerName} account saves',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(sync.message, key: const ValueKey('account-progress-status')),
        if (sync.accountSession != null && !sync.signedIn) ...[
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              onPressed: uiAction(context, sync.busy ? null : sync.signIn),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.black,
              ),
              icon: Icon(
                sync.googleAccount ? Icons.login : Icons.apple,
                size: 24,
              ),
              label: Text(
                'Sign in with ${sync.providerName}',
                style: const TextStyle(fontSize: 17),
              ),
            ),
          ),
        ],
        if (sync.choosing && sync.signedIn) ...[
          const SizedBox(height: 12),
          Text('This device: ${summary(sync.profile)}'),
          if (sync.cloudProfile case final cloud?)
            Text('Account: ${summary(cloud)}'),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: uiAction(
                  context,
                  sync.busy ? null : () => choose(context, cloud: false),
                ),
                child: const Text('USE THIS DEVICE'),
              ),
              if (sync.cloudProfile != null)
                TextButton(
                  onPressed: uiAction(
                    context,
                    sync.busy ? null : () => choose(context, cloud: true),
                  ),
                  child: const Text('USE ACCOUNT SAVE'),
                ),
            ],
          ),
        ],
        if (sync.signedIn && sync.state != CloudProgressState.deletionPending)
          TextButton.icon(
            onPressed: uiAction(context, sync.busy ? null : sync.sync),
            icon: const Icon(Icons.sync),
            label: const Text('SYNC NOW'),
          ),
        if (sync.busy) const LinearProgressIndicator(),
        if (sync.accountSession != null &&
            sync.signedIn &&
            sync.state == CloudProgressState.unavailable)
          TextButton(
            onPressed: uiAction(context, sync.busy ? null : sync.signIn),
            child: Text('RECONNECT ${sync.providerName.toUpperCase()} ACCOUNT'),
          ),
        if (sync.accountSession != null && sync.signedIn)
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: uiAction(context, sync.busy ? null : sync.signOut),
                child: const Text('SIGN OUT'),
              ),
              TextButton(
                onPressed: uiAction(
                  context,
                  sync.busy ? null : () => deleteAccount(context),
                ),
                child: Text(
                  sync.state == CloudProgressState.deletionPending
                      ? 'RETRY ACCOUNT DELETION'
                      : 'DELETE ACCOUNT',
                ),
              ),
            ],
          ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Manual backup'),
          subtitle: const Text('Keep an extra copy or restore an older backup'),
          children: [
            const Text(
              'Copy a backup and keep it somewhere safe. Restore replaces your current progress.',
            ),
            manualBackup,
          ],
        ),
      ],
    ),
  );
}
