import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A one-off storage message for the UI to show.
enum StorageNotice { recoveredFromUnreadableData, saveFailed }

/// Holds the notice waiting to be shown, or `null` when there is none.
///
/// The UI shows each notice once and then calls [clear].
class StorageNoticeNotifier extends Notifier<StorageNotice?> {
  @override
  StorageNotice? build() => null;

  void show(StorageNotice notice) => state = notice;

  void clear() => state = null;
}

final storageNoticeProvider =
    NotifierProvider<StorageNoticeNotifier, StorageNotice?>(
  StorageNoticeNotifier.new,
);
