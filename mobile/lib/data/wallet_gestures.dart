import 'tutorial_history.dart';

enum WalletGesture { swipe, reorder }

class WalletGestures {
  WalletGestures(String email, {required bool demo})
    : _prefix = TutorialHistory.accountKey(email, demo: demo);

  final String _prefix;
  final _history = TutorialHistory();

  bool knows(WalletGesture gesture) =>
      _history.knows('$_prefix.${gesture.name}');

  Future<void> restore() async {
    for (final gesture in WalletGesture.values) {
      await _history.restore('$_prefix.${gesture.name}');
    }
  }

  void learn(WalletGesture gesture) =>
      _history.markSeen('$_prefix.${gesture.name}');
}
