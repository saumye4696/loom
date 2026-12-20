import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Keeps a 16-pt margin on each side of a dialog on a phone, and caps it at
/// shadcn's usual 512 pt on wider screens.
BoxConstraints dialogConstraints(BuildContext context) => BoxConstraints(
      maxWidth: math.min(512, MediaQuery.sizeOf(context).width - 32),
    );
