/// Minimal, safe XML tree for Flux configuration files.
///
/// Flux configs use a small XML subset (elements, attributes, text,
/// comments, self-closing tags). Parsing it ourselves keeps flux_core
/// dependency-free and lets the security model (PRD §29) be enforced at
/// parse time: DTD/ENTITY declarations and processing instructions other
/// than the XML declaration are rejected outright.
library;

class FluxXmlException implements Exception {
  FluxXmlException(this.message);
  final String message;
  @override
  String toString() => 'FluxXmlException: $message';
}

class XmlNode {
  XmlNode(this.name, {Map<String, String>? attributes, List<XmlNode>? children, this.text = ''})
      : attributes = attributes ?? <String, String>{},
        children = children ?? <XmlNode>[];

  final String name;
  final Map<String, String> attributes;
  final List<XmlNode> children;
  String text;

  XmlNode? find(String childName) {
    for (final c in children) {
      if (c.name == childName) return c;
    }
    return null;
  }

  List<XmlNode> findAll(String childName) =>
      children.where((c) => c.name == childName).toList();

  /// Finds a node by a slash path such as `layout/tabs` from this node.
  /// A segment may carry a 0-based occurrence index, `gesture[2]`,
  /// selecting the third child with that name — needed to address
  /// repeated siblings (gestures, filter lists, tools). Plain segments
  /// keep the original first-match behaviour.
  XmlNode? findPath(String path) {
    var current = this;
    for (final part in path.split('/').where((p) => p.isNotEmpty)) {
      final match = RegExp(r'^([^\[\]]+)(?:\[(\d+)\])?$').firstMatch(part);
      if (match == null) return null;
      final name = match.group(1)!;
      final index = int.tryParse(match.group(2) ?? '') ?? 0;
      final candidates = current.findAll(name);
      if (index >= candidates.length) return null;
      current = candidates[index];
    }
    return current;
  }

  Iterable<XmlNode> get descendants sync* {
    for (final c in children) {
      yield c;
      yield* c.descendants;
    }
  }

  XmlNode deepCopy() => XmlNode(
        name,
        attributes: Map.of(attributes),
        children: children.map((c) => c.deepCopy()).toList(),
        text: text,
      );

  String toXml({int indent = 0}) {
    final pad = '  ' * indent;
    final attrs = attributes.entries.map((e) => ' ${e.key}="${_escapeAttr(e.value)}"').join();
    if (children.isEmpty && text.isEmpty) return '$pad<$name$attrs/>';
    if (children.isEmpty) return '$pad<$name$attrs>${_escapeText(text)}</$name>';
    final buf = StringBuffer('$pad<$name$attrs>\n');
    if (text.trim().isNotEmpty) buf.writeln('$pad  ${_escapeText(text.trim())}');
    for (final c in children) {
      buf.writeln(c.toXml(indent: indent + 1));
    }
    buf.write('$pad</$name>');
    return buf.toString();
  }

  static String _escapeAttr(String v) =>
      v.replaceAll('&', '&amp;').replaceAll('"', '&quot;').replaceAll('<', '&lt;');
  static String _escapeText(String v) =>
      v.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
}

/// Parses [source] into an [XmlNode] tree, rejecting anything outside the
/// safe Flux subset.
XmlNode parseFluxXml(String source) {
  if (source.contains('<!DOCTYPE') || source.contains('<!ENTITY')) {
    throw FluxXmlException('DTD/ENTITY declarations are forbidden (XXE protection)');
  }
  final parser = _Parser(source);
  return parser.parseDocument();
}

class _Parser {
  _Parser(this.s) : _i = 0;
  final String s;
  int _i;

  bool get _eof => _i >= s.length;

  void _skipMisc() {
    while (true) {
      while (!_eof && s[_i].trim().isEmpty) {
        _i++;
      }
      if (s.startsWith('<!--', _i)) {
        final end = s.indexOf('-->', _i);
        if (end < 0) throw FluxXmlException('Unterminated comment');
        _i = end + 3;
        continue;
      }
      if (s.startsWith('<?xml', _i)) {
        final end = s.indexOf('?>', _i);
        if (end < 0) throw FluxXmlException('Unterminated XML declaration');
        _i = end + 2;
        continue;
      }
      if (s.startsWith('<?', _i)) {
        throw FluxXmlException('Processing instructions are not allowed in Flux config');
      }
      break;
    }
  }

  XmlNode parseDocument() {
    _skipMisc();
    final root = _parseElement();
    _skipMisc();
    if (!_eof) throw FluxXmlException('Trailing content after root element');
    return root;
  }

  String _readName() {
    final start = _i;
    while (!_eof && RegExp(r'[A-Za-z0-9_.\-]').hasMatch(s[_i])) {
      _i++;
    }
    if (start == _i) throw FluxXmlException('Expected element/attribute name at $_i');
    return s.substring(start, _i);
  }

  XmlNode _parseElement() {
    if (_eof || s[_i] != '<') throw FluxXmlException('Expected < at $_i');
    _i++; // <
    final name = _readName();
    final node = XmlNode(name);
    // Attributes
    while (true) {
      while (!_eof && s[_i] == ' ') {
        _i++;
      }
      if (s.startsWith('/>', _i)) {
        _i += 2;
        return node;
      }
      if (!_eof && s[_i] == '>') {
        _i++;
        break;
      }
      final attrName = _readName();
      while (!_eof && s[_i] == ' ') {
        _i++;
      }
      if (_eof || s[_i] != '=') throw FluxXmlException('Expected = after $attrName');
      _i++;
      while (!_eof && s[_i] == ' ') {
        _i++;
      }
      if (_eof || (s[_i] != '"' && s[_i] != "'")) {
        throw FluxXmlException('Expected quoted value for $attrName');
      }
      final quote = s[_i];
      _i++;
      final end = s.indexOf(quote, _i);
      if (end < 0) throw FluxXmlException('Unterminated attribute $attrName');
      node.attributes[attrName] = _unescape(s.substring(_i, end));
      _i = end + 1;
    }
    // Content
    final textBuf = StringBuffer();
    while (true) {
      if (_eof) throw FluxXmlException('Unterminated element <$name>');
      if (s.startsWith('<!--', _i)) {
        final end = s.indexOf('-->', _i);
        if (end < 0) throw FluxXmlException('Unterminated comment');
        _i = end + 3;
        continue;
      }
      if (s.startsWith('</', _i)) {
        _i += 2;
        final close = _readName();
        if (close != name) throw FluxXmlException('Mismatched </$close> for <$name>');
        while (!_eof && s[_i] == ' ') {
          _i++;
        }
        if (_eof || s[_i] != '>') throw FluxXmlException('Expected > closing <$name>');
        _i++;
        break;
      }
      if (s[_i] == '<') {
        node.children.add(_parseElement());
        continue;
      }
      final next = s.indexOf('<', _i);
      final chunk = next < 0 ? s.substring(_i) : s.substring(_i, next);
      textBuf.write(_unescape(chunk));
      _i = next < 0 ? s.length : next;
    }
    node.text = textBuf.toString().trim();
    return node;
  }

  static String _unescape(String v) => v
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
}
