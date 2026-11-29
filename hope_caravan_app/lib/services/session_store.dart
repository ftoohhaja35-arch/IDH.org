import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SessionData {
  const SessionData({
    required this.userId,
    required this.site,
    required this.arabic,
    required this.loginAt,
  });

  final String userId;
  final String site;
  final bool arabic;
  final DateTime loginAt;

  Map<String, Object?> toJson() => {
        'userId': userId,
        'site': site,
        'arabic': arabic,
        'loginAt': loginAt.toUtc().toIso8601String(),
      };

  factory SessionData.fromJson(Map<String, Object?> json) {
    return SessionData(
      userId: json['userId']?.toString() ?? '',
      site: json['site']?.toString() ?? 'Tawila',
      arabic: json['arabic'] != false,
      loginAt: DateTime.tryParse(json['loginAt']?.toString() ?? '')?.toLocal() ?? DateTime.now(),
    );
  }
}

/// Offline session. It stays on the device for 16 hours, then the password is required again.
class SessionStore {
  static const _sessionKey = 'hope_session_v1';
  static const _langKey = 'hope_arabic';
  static const duration = Duration(hours: 16);

  Future<SessionData?> read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_sessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final session = SessionData.fromJson(decoded.map((key, value) => MapEntry(key.toString(), value)));
      if (DateTime.now().difference(session.loginAt) > duration) {
        await prefs.remove(_sessionKey);
        return null;
      }
      return session;
    } catch (_) {
      return null;
    }
  }

  Future<void> write(SessionData session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, jsonEncode(session.toJson()));
    await prefs.setBool(_langKey, session.arabic);
  }

  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }

  Future<bool> readArabic() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_langKey) ?? true;
  }

  Future<void> writeArabic(bool arabic) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_langKey, arabic);
  }
}
