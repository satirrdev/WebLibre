/// Rollback system (PRD §15). Every applied change is committed as a
/// history entry holding the full previous config text, so rollback is a
/// restore, never a guess. Writes go through [ConfigStore], whose file
/// implementation must write atomically (write temp file, then rename).
library;

abstract class ConfigStore {
  String? read(String name);
  void writeAtomic(String name, String contents);
}

class MemoryConfigStore implements ConfigStore {
  final Map<String, String> files = {};
  @override
  String? read(String name) => files[name];
  @override
  void writeAtomic(String name, String contents) => files[name] = contents;
}

class HistoryEntry {
  HistoryEntry({
    required this.id,
    required this.configName,
    required this.label,
    required this.previousText,
  });
  final int id;
  final String configName;
  final String label;

  /// Full config text before the change; empty for the first commit.
  final String previousText;
}

class ConfigHistory {
  ConfigHistory(this.store);
  final ConfigStore store;
  final List<HistoryEntry> entries = [];
  int _nextId = 1;

  String? currentText(String configName) => store.read(configName);

  /// Commits [newText] for [configName], remembering what it replaced.
  HistoryEntry commit(String configName, String newText, {String label = ''}) {
    final previous = store.read(configName) ?? '';
    store.writeAtomic(configName, newText);
    final entry = HistoryEntry(
      id: _nextId++,
      configName: configName,
      label: label,
      previousText: previous,
    );
    entries.add(entry);
    return entry;
  }

  /// Restores the config to the state before entry [entryId] was applied
  /// (PRD §15: "Rollback -> #103"). Returns the restored text.
  String rollbackTo(int entryId) {
    final entry = entries.firstWhere(
      (e) => e.id == entryId,
      orElse: () => throw StateError('No history entry #$entryId'),
    );
    store.writeAtomic(entry.configName, entry.previousText);
    entries.removeWhere((e) => e.id >= entryId && e.configName == entry.configName);
    return entry.previousText;
  }
}
