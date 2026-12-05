/// Visual config editor model (PRD Phase 4, editor half).
///
/// Turns a parsed config tree into a form: every element that carries
/// attributes becomes a section, every attribute a field whose kind is
/// inferred from the component registry (PRD §28) and the current
/// value. The editor UI renders these fields; the user's edits come
/// back as a plain map and [FluxConfigForm.buildPatch] turns the
/// changed ones into a [ConfigPatch], so editor changes travel the
/// exact same validate → preview → apply → commit path as agent
/// patches (PRD §17) and stay rollback-able.
library;

import 'component_registry.dart';
import 'config_engine.dart';
import 'xml_node.dart';

enum FluxFieldKind { toggle, choice, number, text }

class FluxFormField {
  const FluxFormField({
    required this.path,
    required this.element,
    required this.attribute,
    required this.originalValue,
    required this.kind,
    this.options = const [],
  });

  /// Indexed slash path of the owning element, e.g. `layout/tabs` or
  /// `gesture[2]` (see [XmlNode.findPath]).
  final String path;
  final String element;
  final String attribute;
  final String originalValue;
  final FluxFieldKind kind;

  /// Allowed values for [FluxFieldKind.choice], in display order.
  final List<String> options;

  /// Key under which this field's edited value travels in edit maps.
  String get key => '$path.$attribute';
}

class FluxFormSection {
  const FluxFormSection({
    required this.path,
    required this.element,
    required this.fields,
    this.occurrence,
  });

  final String path;
  final String element;

  /// 0-based occurrence among same-named siblings, or null when the
  /// element name is unique under its parent.
  final int? occurrence;
  final List<FluxFormField> fields;

  String get title =>
      occurrence == null ? element : '$element #${occurrence! + 1}';
}

class FluxConfigForm {
  const FluxConfigForm({
    required this.configName,
    required this.rootName,
    required this.sections,
  });

  final String configName;
  final String rootName;
  final List<FluxFormSection> sections;

  List<FluxFormField> get fields =>
      [for (final s in sections) ...s.fields];

  /// Builds a patch from [edits] (field key → new value). Entries that
  /// match the original value, or that do not belong to this form, are
  /// ignored, so the resulting patch contains only real changes.
  ConfigPatch buildPatch(Map<String, String> edits, {String label = ''}) {
    final byKey = {for (final f in fields) f.key: f};
    final changes = <ConfigChange>[];
    for (final entry in edits.entries) {
      final field = byKey[entry.key];
      if (field == null || entry.value == field.originalValue) continue;
      changes.add(ConfigChange(
        path: field.path,
        attribute: field.attribute,
        value: entry.value,
      ));
    }
    return ConfigPatch(
      configName: configName,
      label: label.isEmpty ? 'Editor: $configName' : label,
      changes: changes,
    );
  }
}

/// Value domains that are known outside the component registry, which
/// only covers UI components. Kept deliberately small: a wrong guess
/// here would offer the user values the config never meant to take.
const Map<String, Map<String, List<String>>> _knownDomains = {
  'shield': {
    'level': ['off', 'standard', 'strict'],
  },
};

FluxFieldKind _inferKind(String element, String attribute, String value) {
  if (value == 'true' || value == 'false') return FluxFieldKind.toggle;
  final spec = componentRegistry[element];
  final allowed = spec?.attributes[attribute];
  if (allowed != null && allowed.length > 2) return FluxFieldKind.choice;
  if (_knownDomains[element]?[attribute] != null) {
    return FluxFieldKind.choice;
  }
  if (RegExp(r'^\d+$').hasMatch(value)) return FluxFieldKind.number;
  return FluxFieldKind.text;
}

List<String> _optionsFor(String element, String attribute) {
  final allowed = componentRegistry[element]?.attributes[attribute];
  if (allowed != null) return allowed.toList();
  return _knownDomains[element]?[attribute] ?? const [];
}

/// Builds the editor form for [root]. The root element's own
/// attributes (the config `version`) are structural and never fields.
FluxConfigForm buildConfigForm(String configName, XmlNode root) {
  final sections = <FluxFormSection>[];

  void walk(XmlNode parent, String parentPath) {
    final totals = <String, int>{};
    for (final child in parent.children) {
      totals[child.name] = (totals[child.name] ?? 0) + 1;
    }
    final seen = <String, int>{};
    for (final child in parent.children) {
      final occurrence = (totals[child.name] ?? 1) > 1
          ? (seen[child.name] = (seen[child.name] ?? -1) + 1)
          : null;
      final segment =
          occurrence == null ? child.name : '${child.name}[$occurrence]';
      final path = parentPath.isEmpty ? segment : '$parentPath/$segment';
      if (child.attributes.isNotEmpty) {
        sections.add(FluxFormSection(
          path: path,
          element: child.name,
          occurrence: occurrence,
          fields: [
            for (final attr in child.attributes.entries)
              FluxFormField(
                path: path,
                element: child.name,
                attribute: attr.key,
                originalValue: attr.value,
                kind: _inferKind(child.name, attr.key, attr.value),
                options: _optionsFor(child.name, attr.key),
              ),
          ],
        ));
      }
      walk(child, path);
    }
  }

  walk(root, '');
  return FluxConfigForm(
    configName: configName,
    rootName: root.name,
    sections: sections,
  );
}
