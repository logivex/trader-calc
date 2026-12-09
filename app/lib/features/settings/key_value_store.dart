import 'package:shared_preferences/shared_preferences.dart';

/// Small key-value store for app settings. Strings only: every setting is
/// stored as a short text value, and a value that cannot be read back is
/// treated as missing, so a damaged store never stops the app from starting.
///
/// Implementations must not throw: [readString] returns `null` and
/// [writeString] completes normally when the platform store fails.
abstract interface class KeyValueStore {
  /// The stored text, or `null` when the key is missing or unreadable.
  String? readString(String key);

  /// Stores [value] under [key]. A failed write is dropped silently; the
  /// setting still applies for the running session.
  Future<void> writeString(String key, String value);
}

/// Store held in memory only. The default in tests and the fallback when the
/// platform store cannot be opened. Also usable as a fake: [data] can be
/// pre-filled, including with values of the wrong kind.
class MemoryKeyValueStore implements KeyValueStore {
  MemoryKeyValueStore([Map<String, String>? initial]) : data = {...?initial};

  final Map<String, String> data;

  @override
  String? readString(String key) => data[key];

  @override
  Future<void> writeString(String key, String value) async {
    data[key] = value;
  }
}

/// Store on top of `shared_preferences` (all four platforms).
class SharedPreferencesStore implements KeyValueStore {
  const SharedPreferencesStore(this._prefs);

  final SharedPreferences _prefs;

  /// Opens the platform store, or an empty [MemoryKeyValueStore] when that
  /// fails, so settings still work for the session.
  static Future<KeyValueStore> open() async {
    try {
      return SharedPreferencesStore(await SharedPreferences.getInstance());
    } catch (_) {
      return MemoryKeyValueStore();
    }
  }

  @override
  String? readString(String key) {
    try {
      // Throws a TypeError when the key holds a value that is not a string.
      return _prefs.getString(key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeString(String key, String value) async {
    try {
      await _prefs.setString(key, value);
    } catch (_) {
      // Dropped on purpose, see [KeyValueStore.writeString].
    }
  }
}
