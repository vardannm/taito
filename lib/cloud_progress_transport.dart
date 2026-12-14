import 'package:flutter/foundation.dart';

/// A signed-in account's server save, protected by compare-and-save revisions.
abstract interface class CloudProgressTransport {
  Future<Map<String, dynamic>> read();
  Future<Map<String, dynamic>> write({
    required String account,
    required String snapshot,
    required String? revision,
  });
  void watch(VoidCallback onAccountChanged, {VoidCallback? onRemoteChanged});
  void dispose();
}

abstract interface class CloudAccountTransport
    implements CloudProgressTransport {
  bool get signedIn;
  Future<void> signIn();
  Future<void> signOut();
  Future<void> deleteAccount();
}
