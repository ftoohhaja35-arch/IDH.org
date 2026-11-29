import 'package:shared_preferences/shared_preferences.dart';

class SupabaseSettings {
  const SupabaseSettings({this.url, this.anonKey});

  final String? url;
  final String? anonKey;
}

abstract class SupabaseSettingsStore {
  Future<SupabaseSettings> read();
  Future<void> write({required String url, required String anonKey});
  Future<void> clear();
}

class PrefsSupabaseSettingsStore implements SupabaseSettingsStore {
  static const urlKey = 'hope_supabase_url';
  static const keyKey = 'hope_supabase_anon_key';

  @override
  Future<SupabaseSettings> read() async {
    final prefs = await SharedPreferences.getInstance();
    return SupabaseSettings(
      url: prefs.getString(urlKey),
      anonKey: prefs.getString(keyKey),
    );
  }

  @override
  Future<void> write({required String url, required String anonKey}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(urlKey, url);
    await prefs.setString(keyKey, anonKey);
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(urlKey);
    await prefs.remove(keyKey);
  }
}

class MemorySupabaseSettingsStore implements SupabaseSettingsStore {
  SupabaseSettings _saved = const SupabaseSettings();

  @override
  Future<SupabaseSettings> read() async => _saved;

  @override
  Future<void> write({required String url, required String anonKey}) async {
    _saved = SupabaseSettings(url: url, anonKey: anonKey);
  }

  @override
  Future<void> clear() async {
    _saved = const SupabaseSettings();
  }
}
