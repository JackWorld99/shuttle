import 'package:localsend_app/provider/persistence_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// Shuttle, PC: whether what my own devices send is copied right away, ready to paste.
final autoCopyProvider = NotifierProvider<AutoCopyNotifier, bool>((ref) => AutoCopyNotifier());

class AutoCopyNotifier extends Notifier<bool> {
  @override
  bool init() => ref.read(persistenceProvider).getAutoCopy();

  Future<void> set(bool on) async {
    await ref.read(persistenceProvider).setAutoCopy(on);
    state = on;
  }
}
