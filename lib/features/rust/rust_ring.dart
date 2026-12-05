import 'package:material_ui/material_ui.dart';

import '../../domain/rust.dart';
import '../../ui/theme.dart';

/// The patina colour of [shade]: the rust token at 0.5, 0.75 or 1.
Color rustRingColor(RustShade shade) => MeskColors.rust.withValues(
  alpha: switch (shade) {
    RustShade.light => 0.5,
    RustShade.noticeable => 0.75,
    RustShade.deep => 1,
  },
);

/// The stroke width of the ring: it thickens with the rust.
double rustRingWidth(RustShade shade) => switch (shade) {
  RustShade.light => 2,
  RustShade.noticeable => 2.5,
  RustShade.deep => 3,
};

/// The clear space between the ringed shape and its ring.
const double rustRingGap = 2;

/// "20 gündür dinleniyor".
String restingText(int days) => '$days gündür dinleniyor';
