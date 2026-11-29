import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Offline password check for the caravan devices.
///
/// Hash is hex SHA-256 of `salt|password`. This is not a substitute for
/// Supabase Auth once accounts move online; it lets a nurse sign in with
/// no network. Demo builds ship the password in the README and on the
/// login screen so training can start on day one. Change it before any
/// deployment that leaves the team.
const String kDemoPassword = 'Hope@2026';

String hashPassword(String password, String salt) {
  return sha256.convert(utf8.encode('$salt|$password')).toString();
}

bool verifyPassword(String password, String salt, String expectedHash) {
  final got = hashPassword(password, salt);
  if (got.length != expectedHash.length) return false;
  var diff = 0;
  for (var i = 0; i < got.length; i++) {
    diff |= got.codeUnitAt(i) ^ expectedHash.codeUnitAt(i);
  }
  return diff == 0;
}
