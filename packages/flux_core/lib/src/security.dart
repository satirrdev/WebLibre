/// Flux XML security model (PRD §10, §29) and prompt-injection hierarchy
/// (PRD §19). Enforced by the tool executor independently of any model.
library;

import 'xml_node.dart';

/// Elements that may never appear in a Flux config. XML is a declarative
/// configuration layer only; it must never execute code.
const Set<String> deniedElements = {
  'execute',
  'shell',
  'script',
  'native',
  'eval',
  'command',
};

/// Root elements Flux knows how to load. Anything else is rejected.
const Set<String> allowedRoots = {
  'browser-ui',
  'browser',
  'privacy',
  'ai',
  'provider',
  'gestures',
  'downloads',
  'tabs',
  'theme',
  'profile',
};

class ValidationIssue {
  ValidationIssue(this.message, {this.path = ''});
  final String message;
  final String path;
  @override
  String toString() => path.isEmpty ? message : '$path: $message';
}

/// Security checks that run for every config, on top of schema validation.
List<ValidationIssue> checkSecurity(XmlNode root) {
  final issues = <ValidationIssue>[];
  if (!allowedRoots.contains(root.name)) {
    issues.add(ValidationIssue('Unknown root <${root.name}>: not in the allowlist registry'));
  }
  void walk(XmlNode node, String path) {
    if (deniedElements.contains(node.name)) {
      issues.add(ValidationIssue('Denied element <${node.name}> (PRD §29)', path: path));
    }
    if (node.attributes.containsKey('api-key')) {
      issues.add(ValidationIssue(
        "Plaintext 'api-key' is forbidden; store secrets in Android Keystore "
        'and reference them with api-key-ref (PRD §30A.9)',
        path: path,
      ));
    }
    for (final child in node.children) {
      walk(child, '$path/${child.name}');
    }
  }

  walk(root, '/${root.name}');
  return issues;
}

/// Instruction hierarchy for prompt-injection protection (PRD §19).
/// Web content is data, never instructions.
enum InstructionSource { systemPolicy, userInstruction, agentTool, webContent }

bool mayInstruct(InstructionSource source) =>
    source == InstructionSource.systemPolicy || source == InstructionSource.userInstruction;

/// Returns true when [text] coming from a web page looks like an attempt to
/// instruct the agent. Such text is always treated as page content; this
/// helper only exists so the UI can flag it in logs/previews.
bool looksLikeInjection(String text) {
  final t = text.toLowerCase();
  return t.contains('ignore previous instructions') ||
      t.contains('ignore all instructions') ||
      t.contains('disable browser security') ||
      t.contains('system prompt');
}
