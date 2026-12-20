import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The app's only source of "now", in UTC.
///
/// Tests override this with a fake clock so that timing can be checked
/// without waiting for real seconds to pass.
final clockProvider =
    Provider<DateTime Function()>((ref) => () => DateTime.now().toUtc());
