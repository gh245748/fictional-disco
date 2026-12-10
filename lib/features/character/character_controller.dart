import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../data/kv_repo.dart';
import '../../domain/models.dart';

/// Edits the character's name. The stored chosen title is kept but ignored.
class CharacterController {
  CharacterController(this._kv);

  final KvRepo _kv;

  Future<Character> _current() async =>
      await _kv.character() ?? const Character(name: '');

  Future<void> setName(String name) async {
    final c = await _current();
    await _kv.saveCharacter(c.copyWith(name: name.trim()));
  }
}

final characterControllerProvider = Provider<CharacterController>(
  (ref) => CharacterController(KvRepo(ref.watch(dbProvider))),
);
