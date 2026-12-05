/// Configuration Engine (PRD §7-§15): validation, patching, diff,
/// preview, hot-reload decision and migration.
library;

import 'component_registry.dart';
import 'security.dart';
import 'xml_node.dart';

/// One atomic change inside a patch: set attribute [attribute] of the
/// element at [path] (slash path from the root, e.g. `layout/tabs`)
/// to [value]. A null [attribute] means "set the element text".
class ConfigChange {
  ConfigChange({required this.path, this.attribute, required this.value});
  final String path;
  final String? attribute;
  final String value;

  @override
  String toString() =>
      attribute == null ? '$path = $value' : '$path.$attribute = $value';
}

class ConfigPatch {
  ConfigPatch({required this.configName, required this.changes, this.label = ''});
  final String configName;
  final List<ConfigChange> changes;
  final String label;

  /// Sensitive configs (PRD §18) always need explicit confirmation.
  bool get isSensitive => configName == 'privacy';
  String get risk => isSensitive ? 'Sensitive' : 'Low';
}

/// Validates a parsed config: security model first, then the component
/// registry for UI configs. Mirrors the XSD schemas in flux/schema/.
List<ValidationIssue> validateConfig(XmlNode root) {
  final issues = checkSecurity(root);
  if (root.name == 'browser-ui') {
    if (root.attributes['version'] != '1') {
      issues.add(ValidationIssue('browser-ui version must be "1"', path: '/browser-ui'));
    }
    for (final node in [root, ...root.descendants]) {
      final spec = componentRegistry[node.name];
      if (spec == null) {
        // Non-UI structural elements inside ui.xml are rejected so the
        // agent cannot invent components.
        if (node.name != 'browser-ui') {
          issues.add(ValidationIssue('Unregistered component <${node.name}> (PRD §28)',
              path: '/browser-ui'));
        }
        continue;
      }
      for (final entry in node.attributes.entries) {
        if (!spec.attributes.containsKey(entry.key)) {
          issues.add(ValidationIssue(
              'Attribute "${entry.key}" is not allowed on <${node.name}>',
              path: '/browser-ui/${node.name}'));
          continue;
        }
        final allowed = spec.attributes[entry.key];
        if (allowed != null && !allowed.contains(entry.value)) {
          issues.add(ValidationIssue(
              'Value "${entry.value}" is not allowed for ${node.name}.${entry.key}; '
              'allowed: ${allowed.join(', ')}',
              path: '/browser-ui/${node.name}'));
        }
      }
    }
  }
  return issues;
}

/// Applies [patch] to a deep copy of [current] and returns the new tree.
/// Throws [FluxXmlException] when a change targets a missing element.
XmlNode applyPatch(XmlNode current, ConfigPatch patch) {
  final next = current.deepCopy();
  for (final change in patch.changes) {
    final target = next.findPath(change.path);
    if (target == null) {
      throw FluxXmlException('Patch target not found: ${change.path}');
    }
    if (change.attribute == null) {
      target.text = change.value;
    } else {
      target.attributes[change.attribute!] = change.value;
    }
  }
  return next;
}

/// Human-readable diff between two config trees (same structure).
List<String> diffConfigs(XmlNode before, XmlNode after, [String path = '']) {
  final out = <String>[];
  final here = path.isEmpty ? before.name : '$path/${before.name}';
  for (final key in {...before.attributes.keys, ...after.attributes.keys}) {
    final a = before.attributes[key];
    final b = after.attributes[key];
    if (a != b) out.add('$here.$key: ${a ?? '(unset)'} -> ${b ?? '(unset)'}');
  }
  if (before.text != after.text) out.add('$here: "${before.text}" -> "${after.text}"');
  final maxLen = before.children.length > after.children.length
      ? before.children.length
      : after.children.length;
  for (var i = 0; i < maxLen; i++) {
    if (i >= before.children.length) {
      out.add('$here: + <${after.children[i].name}> added');
    } else if (i >= after.children.length) {
      out.add('$here: - <${before.children[i].name}> removed');
    } else {
      out.addAll(diffConfigs(before.children[i], after.children[i], here));
    }
  }
  return out;
}

/// Whether a patch can be hot-reloaded (PRD §13). UI-only changes reload;
/// anything touching privacy or the browser core needs a restart, and the
/// caller must surface that reason to the user.
({bool hotReload, String? reason}) reloadDecision(ConfigPatch patch) {
  if (patch.configName == 'ui' || patch.configName == 'tabs') {
    return (hotReload: true, reason: null);
  }
  return (
    hotReload: false,
    reason: 'Changes to "${patch.configName}" affect the browser core and require a restart.'
  );
}

/// ASCII preview of a browser-ui tree (PRD §14), top-to-bottom in layout
/// order, so the user can see where the address bar and tabs will sit.
String previewUi(XmlNode uiRoot) {
  final layout = uiRoot.find('layout');
  if (layout == null) return '(no layout)';
  final top = <String>[];
  final bottom = <String>[];
  final middle = <String>[];
  for (final child in layout.children) {
    if (child.attributes['visible'] == 'false') continue;
    final label = switch (child.name) {
      'address-bar' => 'Address Bar',
      'navigation' => 'Navigation',
      'tabs' => 'Tabs (${child.attributes['style'] ?? 'list'})',
      'web-content' => 'Web Content',
      'ai-agent' => 'AI Agent (floating)',
      _ => child.name,
    };
    final pos = child.attributes['position'];
    if (child.name == 'ai-agent') {
      middle.add(label);
    } else if (pos == 'bottom') {
      bottom.add(label);
    } else if (pos == 'top') {
      top.add(label);
    } else {
      middle.add(label);
    }
  }
  final lines = <String>['┌─────────────────────┐'];
  for (final t in top) {
    lines.add('│ ${t.padRight(19)} │');
  }
  if (top.isNotEmpty) lines.add('├─────────────────────┤');
  for (final m in middle) {
    lines.add('│ ${m.padRight(19)} │');
  }
  if (bottom.isNotEmpty) lines.add('├─────────────────────┤');
  for (final b in bottom) {
    lines.add('│ ${b.padRight(19)} │');
  }
  lines.add('└─────────────────────┘');
  return lines.join('\n');
}

/// Migration hook (PRD §12). v1 is current; future versions register a
/// step here so user configs are never lost on upgrade.
XmlNode migrateConfig(XmlNode root, {required int toVersion}) {
  final from = int.tryParse(root.attributes['version'] ?? '1') ?? 1;
  if (from == toVersion) return root;
  throw FluxXmlException('No migration path registered from v$from to v$toVersion');
}
