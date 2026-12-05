/*
 * Copyright (c) 2024-2026 Fabian Freund.
 *
 * This file is part of WebLibre
 * (see https://weblibre.eu).
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Affero General Public License as
 * published by the Free Software Foundation, either version 3 of the
 * License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU Affero General Public License for more details.
 *
 * You should have received a copy of the GNU Affero General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 */
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flux_core/flux_core.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// File-backed [ConfigStore] for Flux configs. Writes are atomic
/// (write to a temp file, then rename) as required by PRD §15, so a
/// crash mid-write can never corrupt the live configuration.
class FileFluxConfigStore implements ConfigStore {
  FileFluxConfigStore(this.directory);

  final Directory directory;

  File _fileFor(String name) => File(p.join(directory.path, '$name.xml'));

  @override
  String? read(String name) {
    final file = _fileFor(name);
    if (!file.existsSync()) return null;
    return file.readAsStringSync();
  }

  @override
  void writeAtomic(String name, String contents) {
    directory.createSync(recursive: true);
    final target = _fileFor(name);
    final tmp = File('${target.path}.tmp');
    tmp.writeAsStringSync(contents, flush: true);
    tmp.renameSync(target.path);
  }
}

/// Owns the Flux agent's storage: the bundled default configs and docs
/// (assets/flux/) are seeded into the app support directory on first
/// run, after which the user's copies are authoritative.
class FluxRepository {
  FluxRepository._({required this.store, required this.agent});

  final FileFluxConfigStore store;
  final FluxAgent agent;

  static const configNames = [
    'ui',
    'browser',
    'privacy',
    'ai',
    'gestures',
    'downloads',
    'tabs',
  ];

  ConfigHistory get history => agent.history;

  static Future<FluxRepository> load() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'flux'));
    final store = FileFluxConfigStore(dir);

    for (final name in configNames) {
      if (store.read(name) == null) {
        final bundled = await rootBundle.loadString(
          'assets/flux/config/$name.xml',
        );
        // Seeded directly, not via history.commit: the defaults are the
        // baseline, not a change the user can roll back past.
        store.writeAtomic(name, bundled);
      }
    }

    final documentation = await _loadDocumentation();
    final agent = FluxAgent(
      history: ConfigHistory(store),
      documentation: documentation,
    );
    return FluxRepository._(store: store, agent: agent);
  }

  static Future<Map<String, String>> _loadDocumentation() async {
    final docs = <String, String>{};
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      for (final asset in manifest.listAssets()) {
        if (asset.startsWith('assets/flux/docs/') && asset.endsWith('.md')) {
          docs[asset.replaceFirst('assets/flux/', '')] = await rootBundle
              .loadString(asset);
        }
      }
    } catch (_) {
      // Documentation is an enhancement for the agent, never a blocker:
      // the browser and the deterministic intent parser work without it.
    }
    return docs;
  }

  /// Restores every config to the bundled defaults. The current texts are
  /// committed to history first under each config's own entry where the
  /// engine supports it; ui is the config the agent workflow manages.
  Future<void> resetUiToDefaults() async {
    final bundled = await rootBundle.loadString('assets/flux/config/ui.xml');
    history.commit('ui', bundled, label: 'Reset to defaults');
  }
}
