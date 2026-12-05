import 'package:material_ui/material_ui.dart';

import '../../domain/rust.dart';
import '../../ui/theme.dart';

/// The patina colour of [shade]: the rust token at 0.35, 0.6 or 0.85.
Color rustRingColor(RustShade shade) => MeskColors.rust.withValues(
  alpha: switch (shade) {
    RustShade.light => 0.35,
    RustShade.noticeable => 0.6,
    RustShade.deep => 0.85,
  },
);

/// "20 gündür dinleniyor".
String restingText(int days) => '$days gündür dinleniyor';
