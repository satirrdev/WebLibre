/// Flux Agent (PRD §6, §16-§19): the agent never touches the app
/// directly. It works through typed tools, every tool call is checked
/// against the permission layer by the executor — independently of the
/// model — and config changes follow the full workflow:
/// read -> patch -> validate -> preview -> diff -> approval -> apply ->
/// hot reload -> verification -> commit, with rollback on error.
library;

import 'config_engine.dart';
import 'history.dart';
import 'security.dart';
import 'xml_node.dart';

enum PermissionLevel { read, modify, sensitive }

/// The exact tool set from PRD §16. Nothing else is callable.
const Map<String, PermissionLevel> agentTools = {
  'read_documentation': PermissionLevel.read,
  'search_documentation': PermissionLevel.read,
  'get_xml_schema': PermissionLevel.read,
  'validate_xml': PermissionLevel.read,
  'read_config': PermissionLevel.read,
  'inspect_ui': PermissionLevel.read,
  'inspect_browser_state': PermissionLevel.read,
  'get_tab_state': PermissionLevel.read,
  'get_browser_settings': PermissionLevel.read,
  'create_config_patch': PermissionLevel.modify,
  'preview_ui': PermissionLevel.modify,
  'apply_config_patch': PermissionLevel.modify,
  'apply_ui_config': PermissionLevel.modify,
  'reload_ui': PermissionLevel.modify,
  'rollback_config': PermissionLevel.modify,
};

class PermissionDenied implements Exception {
  PermissionDenied(this.message);
  final String message;
  @override
  String toString() => 'PermissionDenied: $message';
}

class AgentSessionResult {
  AgentSessionResult({
    required this.applied,
    required this.diff,
    required this.preview,
    required this.hotReload,
    this.reloadReason,
    this.historyId,
  });
  final bool applied;
  final List<String> diff;
  final String preview;
  final bool hotReload;
  final String? reloadReason;
  final int? historyId;
}

/// Executes the agent workflow over an in-memory set of named configs
/// backed by a [ConfigHistory] (which owns persistence/rollback).
class FluxAgent {
  FluxAgent({
    required this.history,
    required this.documentation,
    this.granted = const {PermissionLevel.read, PermissionLevel.modify},
  });

  final ConfigHistory history;

  /// Documentation corpus: path -> markdown text (PRD §20-§21). Bundled
  /// docs ship with the app, so search works fully offline (PRD §33).
  final Map<String, String> documentation;
  final Set<PermissionLevel> granted;

  void _require(String tool, {bool sensitive = false}) {
    final level = agentTools[tool];
    if (level == null) throw PermissionDenied('Unknown tool "$tool"');
    if (sensitive) {
      if (!granted.contains(PermissionLevel.sensitive)) {
        throw PermissionDenied('Tool "$tool" on sensitive config requires confirmation (PRD §18)');
      }
    } else if (!granted.contains(level)) {
      throw PermissionDenied('Permission $level not granted for tool "$tool"');
    }
  }

  // --- Documentation tools ---
  String readDocumentation(String path) {
    _require('read_documentation');
    final doc = documentation[path];
    if (doc == null) throw FluxXmlException('No documentation at $path');
    return doc;
  }

  List<String> searchDocumentation(String query) {
    _require('search_documentation');
    final q = query.toLowerCase();
    return documentation.entries
        .where((e) => e.key.toLowerCase().contains(q) || e.value.toLowerCase().contains(q))
        .map((e) => e.key)
        .toList();
  }

  // --- Config tools ---
  XmlNode readConfig(String name) {
    _require('read_config');
    final text = history.currentText(name);
    if (text == null) throw FluxXmlException('Config "$name" not found');
    return parseFluxXml(text);
  }

  List<ValidationIssue> validateXml(XmlNode root) {
    _require('validate_xml');
    return validateConfig(root);
  }

  /// Full workflow for one patch (PRD §17). When [confirmedSensitive] is
  /// false and the patch touches a sensitive config, this throws
  /// [PermissionDenied] before anything is applied.
  AgentSessionResult runPatch(
    ConfigPatch patch, {
    bool confirmedSensitive = false,
    String sourceText = '',
    InstructionSource source = InstructionSource.userInstruction,
  }) {
    if (!mayInstruct(source)) {
      // PRD §19: web content can never drive the agent.
      throw PermissionDenied('Instructions from ${source.name} have no authority over the agent');
    }
    _require('create_config_patch');
    if (patch.isSensitive && !confirmedSensitive) {
      throw PermissionDenied('Changing "${patch.configName}" is sensitive and needs user confirmation');
    }
    final current = readConfig(patch.configName);
    final next = applyPatch(current, patch);
    final issues = validateConfig(next);
    if (issues.isNotEmpty) {
      throw FluxXmlException('Patch failed validation: ${issues.join('; ')}');
    }
    final diff = diffConfigs(current, next);
    final preview = patch.configName == 'ui' ? previewUi(next) : '(preview only for ui config)';
    final reload = reloadDecision(patch);
    _require('apply_config_patch');
    final entry = history.commit(
      patch.configName,
      '<?xml version="1.0" encoding="UTF-8"?>\n${next.toXml()}\n',
      label: patch.label,
    );
    // Verification: re-read and confirm the stored text parses clean.
    final verifyIssues = validateConfig(readConfig(patch.configName));
    if (verifyIssues.isNotEmpty) {
      history.rollbackTo(entry.id);
      throw FluxXmlException('Post-apply verification failed, rolled back: ${verifyIssues.join('; ')}');
    }
    return AgentSessionResult(
      applied: true,
      diff: diff,
      preview: preview,
      hotReload: reload.hotReload,
      reloadReason: reload.reason,
      historyId: entry.id,
    );
  }

  String rollback(int historyId) {
    _require('rollback_config');
    return history.rollbackTo(historyId);
  }
}
