import 'dart:convert';

import 'package:loom/data/loom_repository.dart';
import 'package:loom/models/loom.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Stores all looms as one versioned JSON string in shared_preferences.
class SharedPrefsLoomRepository implements LoomRepository {
  SharedPrefsLoomRepository(this._prefs);

  final SharedPreferencesAsync _prefs;

  static const stateKey = 'loom.state';
  static const backupKey = 'loom.state.backup';
  static const currentVersion = 1;

  @override
  Future<LoadResult> load() async {
    final raw = await _prefs.getString(stateKey);
    if (raw == null) return const LoadResult(<Loom>[]);

    final List<Loom> looms;
    try {
      looms = _decode(raw);
    } catch (_) {
      // Never discard data without keeping a copy of it first.
      await _prefs.setString(backupKey, raw);
      await _prefs.remove(stateKey);
      return const LoadResult(<Loom>[], recoveredFromUnreadableData: true);
    }
    return LoadResult(looms);
  }

  @override
  Future<void> save(List<Loom> looms) => _prefs.setString(
        stateKey,
        jsonEncode({
          'version': currentVersion,
          'looms': [for (final loom in looms) loom.toJson()],
        }),
      );

  static List<Loom> _decode(String raw) {
    final json = jsonDecode(raw) as Map<String, dynamic>;
    if (json['version'] != currentVersion) {
      throw FormatException('Unsupported loom data version: ${json['version']}');
    }
    final items = json['looms'] as List<dynamic>;
    return [for (final item in items) Loom.fromJson(item as Map<String, dynamic>)];
  }
}
