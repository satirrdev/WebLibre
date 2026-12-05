/// Config profiles (PRD §15): a profile is a zip holding a
/// `manifest.xml` plus a subset of the Flux config files. Profiles are
/// shareable, so they never carry credentials: `ai.xml` is not a profile
/// file at all (provider endpoints can be personal, and keys must only
/// ever exist as Keystore refs on the device).
///
/// Import is defensive because profiles come from other people:
/// entry-count and size caps, no absolute or parent-traversing paths,
/// an allowlist of file names, UTF-8 only, and every config still has
/// to pass [validateConfig] before anything is applied.
library;

import 'dart:convert';

import 'package:archive/archive.dart';

import 'config_engine.dart';
import 'security.dart';
import 'xml_node.dart';

/// Config files a profile may contain. `ai` is deliberately absent.
const profileConfigNames = [
  'ui',
  'browser',
  'privacy',
  'gestures',
  'downloads',
  'tabs',
];

const maxProfileEntries = 16;
const maxProfileBytes = 2 * 1024 * 1024; // total uncompressed

class FluxProfileException implements Exception {
  FluxProfileException(this.message);
  final String message;
  @override
  String toString() => 'FluxProfileException: $message';
}

class FluxProfileManifest {
  const FluxProfileManifest({
    required this.name,
    this.description = '',
    this.version = '1',
    this.author = '',
    this.tags = const [],
  });

  final String name;
  final String description;
  final String version;
  final String author;
  final List<String> tags;

  XmlNode toXml() => XmlNode(
    'profile',
    attributes: {'schema': 'flux-profile/1'},
    children: [
      XmlNode('name', text: name),
      if (description.isNotEmpty) XmlNode('description', text: description),
      XmlNode('version', text: version),
      if (author.isNotEmpty) XmlNode('author', text: author),
      if (tags.isNotEmpty) XmlNode('tags', text: tags.join(',')),
    ],
  );

  static FluxProfileManifest fromXml(XmlNode root) {
    if (root.name != 'profile') {
      throw FluxProfileException('manifest root must be <profile>');
    }
    String textOf(String element) => root.find(element)?.text.trim() ?? '';
    final name = textOf('name');
    if (name.isEmpty) {
      throw FluxProfileException('manifest has no <name>');
    }
    final tagsRaw = textOf('tags');
    return FluxProfileManifest(
      name: name,
      description: textOf('description'),
      version: textOf('version').isEmpty ? '1' : textOf('version'),
      author: textOf('author'),
      tags: tagsRaw.isEmpty
          ? const []
          : tagsRaw
                .split(',')
                .map((t) => t.trim())
                .where((t) => t.isNotEmpty)
                .toList(),
    );
  }
}

class FluxProfile {
  const FluxProfile({required this.manifest, required this.configs});

  final FluxProfileManifest manifest;

  /// config name (see [profileConfigNames]) -> XML text
  final Map<String, String> configs;
}

List<int> encodeProfile(FluxProfile profile) {
  final archive = Archive();
  void add(String name, String text) {
    final bytes = utf8.encode(text);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('manifest.xml', profile.manifest.toXml().toXml());
  for (final name in profileConfigNames) {
    final text = profile.configs[name];
    if (text != null) add('$name.xml', text);
  }
  return ZipEncoder().encode(archive);
}

FluxProfile decodeProfile(List<int> bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes, verify: true);
  } catch (e) {
    throw FluxProfileException('not a valid zip: $e');
  }

  if (archive.files.length > maxProfileEntries) {
    throw FluxProfileException(
      'too many entries (${archive.files.length} > $maxProfileEntries)',
    );
  }

  var total = 0;
  String? manifestText;
  final configs = <String, String>{};
  final seen = <String>{};

  for (final file in archive.files) {
    if (!file.isFile) continue;
    final name = file.name;
    if (name.startsWith('/') || name.startsWith(r'\') || name.contains('..')) {
      throw FluxProfileException('unsafe entry path: $name');
    }
    if (!seen.add(name)) {
      throw FluxProfileException('duplicate entry: $name');
    }
    total += file.size;
    if (total > maxProfileBytes) {
      throw FluxProfileException(
        'profile too large (> $maxProfileBytes bytes)',
      );
    }

    final String text;
    try {
      text = utf8.decode(file.content as List<int>);
    } catch (_) {
      throw FluxProfileException('entry $name is not UTF-8 text');
    }

    if (name == 'manifest.xml') {
      manifestText = text;
    } else if (name.endsWith('.xml') &&
        profileConfigNames.contains(name.substring(0, name.length - 4))) {
      configs[name.substring(0, name.length - 4)] = text;
    } else {
      throw FluxProfileException('entry not allowed in a profile: $name');
    }
  }

  if (manifestText == null) {
    throw FluxProfileException('manifest.xml missing');
  }
  if (configs.isEmpty) {
    throw FluxProfileException('profile contains no config files');
  }

  final manifest = FluxProfileManifest.fromXml(parseFluxXml(manifestText));
  return FluxProfile(manifest: manifest, configs: configs);
}

/// Validates every config in [profile]; returns config name -> issues.
/// An empty map means the whole profile is valid. Parsing failures are
/// reported as a single issue for that config.
Map<String, List<ValidationIssue>> validateProfile(FluxProfile profile) {
  final problems = <String, List<ValidationIssue>>{};
  for (final entry in profile.configs.entries) {
    try {
      final issues = validateConfig(parseFluxXml(entry.value));
      if (issues.isNotEmpty) problems[entry.key] = issues;
    } on FluxXmlException catch (e) {
      problems[entry.key] = [ValidationIssue(e.message)];
    }
  }
  return problems;
}
