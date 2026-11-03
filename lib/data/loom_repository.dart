import 'package:loom/models/loom.dart';

/// What [LoomRepository.load] found.
class LoadResult {
  const LoadResult(this.looms, {this.recoveredFromUnreadableData = false});

  final List<Loom> looms;

  /// True if stored data could not be read, so it was backed up and Loom
  /// started with an empty list.
  final bool recoveredFromUnreadableData;
}

/// Loads and saves the full list of looms.
///
/// Implementations always save the whole list, so a successful save repairs
/// any earlier failed one.
abstract interface class LoomRepository {
  Future<LoadResult> load();

  Future<void> save(List<Loom> looms);
}
