import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';

/// The Hesapla tab: what-if projections for a skill. A placeholder until the
/// calculator is built.
class HesaplaScreen extends StatelessWidget {
  const HesaplaScreen({super.key, this.skillId});

  /// The skill to preselect, from the `skill` query parameter.
  final String? skillId;

  @override
  Widget build(BuildContext context) => const Scaffold(
    body: SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
        child: Align(
          alignment: Alignment.topLeft,
          child: Text('Hesapla', style: MeskType.screenTitle),
        ),
      ),
    ),
  );
}
