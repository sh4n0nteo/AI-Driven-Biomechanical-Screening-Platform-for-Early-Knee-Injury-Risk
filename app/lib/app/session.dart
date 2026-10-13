import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/domain.dart';

/// This tab's screenings, newest first. Held in memory only (hard rule 5):
/// nothing is written to storage, so closing or reloading the tab clears it.
class SessionNotifier extends Notifier<List<ScreeningResult>> {
  @override
  List<ScreeningResult> build() => const [];

  void add(ScreeningResult result) => state = [result, ...state.where((r) => r.id != result.id)];

  ScreeningResult? byId(String id) => state.where((r) => r.id == id).firstOrNull;

  /// Forgets every trial in this tab. There is nothing on disk to delete.
  void clear() => state = const [];
}

final sessionProvider = NotifierProvider<SessionNotifier, List<ScreeningResult>>(SessionNotifier.new);
