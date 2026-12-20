import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:loom/data/shared_prefs_loom_repository.dart';
import 'package:loom/models/loom.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  late SharedPreferencesAsync prefs;
  late SharedPrefsLoomRepository repository;

  final t0 = DateTime.utc(2026, 11, 3, 9);
  final looms = [
    Loom(
      id: 'a',
      name: 'Deep work',
      createdAt: t0,
      accumulated: const Duration(minutes: 90),
    ),
    Loom(id: 'b', name: 'Écriture ✍️', createdAt: t0)
        .start(t0.add(const Duration(minutes: 1))),
  ];

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    prefs = SharedPreferencesAsync();
    repository = SharedPrefsLoomRepository(prefs);
  });

  test('load returns an empty list when nothing is stored', () async {
    final result = await repository.load();
    expect(result.looms, isEmpty);
    expect(result.recoveredFromUnreadableData, isFalse);
  });

  test('save then load returns the same looms', () async {
    await repository.save(looms);
    final result = await repository.load();
    expect(result.looms, looms);
    expect(result.recoveredFromUnreadableData, isFalse);
  });

  test('save writes version 1 JSON under loom.state', () async {
    await repository.save(looms);
    final raw = await prefs.getString('loom.state');
    final json = jsonDecode(raw!) as Map<String, dynamic>;
    expect(json['version'], 1);
    expect(json['looms'], [for (final loom in looms) loom.toJson()]);
  });

  group('unreadable data is backed up and cleared', () {
    const cases = {
      'not JSON': 'not json',
      'unknown version': '{"version":2,"looms":[]}',
      'missing version': '{"looms":[]}',
      'loom with missing fields': '{"version":1,"looms":[{"id":"a"}]}',
    };

    for (final MapEntry(key: label, value: raw) in cases.entries) {
      test(label, () async {
        await prefs.setString('loom.state', raw);

        final result = await repository.load();

        expect(result.looms, isEmpty);
        expect(result.recoveredFromUnreadableData, isTrue);
        expect(await prefs.getString('loom.state.backup'), raw);
        expect(await prefs.getString('loom.state'), isNull);
      });
    }
  });

  test('the next load after a recovery is a normal empty load', () async {
    await prefs.setString('loom.state', 'not json');
    await repository.load();

    final result = await repository.load();

    expect(result.looms, isEmpty);
    expect(result.recoveredFromUnreadableData, isFalse);
  });
}
