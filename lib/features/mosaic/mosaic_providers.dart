import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../domain/mosaic.dart';

/// Every mosaic panel, oldest first; the last one is being filled.
final mosaicProvider = FutureProvider<List<MosaicPanel>>((ref) async {
  final entries = await ref.watch(entriesProvider.future);
  final skills = await ref.watch(skillsProvider.future);
  return mosaicPanels(
    mosaicTiles(entries, {for (final s in skills) s.id: s.primary}),
  );
});

/// All tracked (non-prior) seconds: where the next tile boundary is.
final trackedSecondsProvider = FutureProvider<int>((ref) async {
  final entries = await ref.watch(entriesProvider.future);
  var total = 0;
  for (final e in entries) {
    if (!e.isPrior) total += e.seconds;
  }
  return total;
});
