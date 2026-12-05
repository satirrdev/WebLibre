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
import 'dart:typed_data';

import 'package:flux_core/flux_core.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:weblibre/features/flux/data/flux_repository.dart';
import 'package:weblibre/features/flux/domain/flux_toolbar_bridge.dart';

final fluxRepositoryProvider = FutureProvider<FluxRepository>(
  (ref) => FluxRepository.load(),
);

/// A patch the agent has prepared but not applied yet (PRD §14, §17):
/// the user sees the diff and preview first, then decides.
class FluxProposal {
  const FluxProposal({
    required this.patch,
    required this.summary,
    required this.diff,
    required this.preview,
  });

  final ConfigPatch patch;
  final String summary;
  final List<String> diff;
  final String preview;

  String get risk => patch.risk;
}

/// The live, parsed Flux UI configuration. Widgets that watch
/// [fluxControllerProvider] rebuild when a patch is applied — that
/// rebuild *is* the hot reload for Flux-driven UI (PRD §13).
class FluxUiState {
  const FluxUiState({
    required this.addressBarPosition,
    required this.addressBarFloating,
    required this.tabsStyle,
    required this.navigationVisible,
    required this.agentVisible,
    required this.themeRef,
    required this.history,
    this.pending,
    this.lastMessage,
    this.mappingApplied = const [],
    this.mappingUnsupported = const [],
  });

  final String addressBarPosition;
  final bool addressBarFloating;
  final String tabsStyle;
  final bool navigationVisible;
  final bool agentVisible;
  final String themeRef;
  final List<HistoryEntry> history;
  final FluxProposal? pending;
  final String? lastMessage;

  /// What the last toolbar mapping actually changed in the real browser
  /// chrome, and what it could not express there (from the bridge plan).
  final List<String> mappingApplied;
  final List<String> mappingUnsupported;

  FluxUiState copyWith({
    FluxProposal? pending,
    bool clearPending = false,
    String? lastMessage,
    List<HistoryEntry>? history,
  }) {
    return FluxUiState(
      addressBarPosition: addressBarPosition,
      addressBarFloating: addressBarFloating,
      tabsStyle: tabsStyle,
      navigationVisible: navigationVisible,
      agentVisible: agentVisible,
      themeRef: themeRef,
      history: history ?? this.history,
      pending: clearPending ? null : (pending ?? this.pending),
      lastMessage: lastMessage ?? this.lastMessage,
    );
  }
}

class FluxController extends AsyncNotifier<FluxUiState> {
  @override
  Future<FluxUiState> build() async {
    final repo = await ref.watch(fluxRepositoryProvider.future);
    return _readState(repo);
  }

  FluxUiState _readState(
    FluxRepository repo, {
    String? message,
    FluxToolbarPlan? plan,
  }) {
    final ui = repo.agent.readConfig('ui');
    final layout = ui.find('layout');
    String attr(String component, String name, String fallback) =>
        layout?.find(component)?.attributes[name] ?? fallback;
    bool attrBool(String component, String name, bool fallback) =>
        switch (attr(component, name, fallback.toString())) {
          'true' => true,
          'false' => false,
          _ => fallback,
        };
    return FluxUiState(
      addressBarPosition: attr('address-bar', 'position', 'top'),
      addressBarFloating: attrBool('address-bar', 'floating', false),
      tabsStyle: attr('tabs', 'style', 'list'),
      navigationVisible: attrBool('navigation', 'visible', true),
      agentVisible: attrBool('ai-agent', 'visible', true),
      themeRef: ui.find('theme')?.attributes['ref'] ?? 'glass',
      history: List.of(repo.history.entries.reversed),
      lastMessage: message,
      mappingApplied: plan?.applied ?? const [],
      mappingUnsupported: plan?.unsupported ?? const [],
    );
  }

  /// Pushes the current ui.xml into the real browser chrome and returns
  /// the plan, so callers can show what landed and what did not.
  Future<FluxToolbarPlan> _syncToolbar(FluxRepository repo) {
    return FluxToolbarBridge(ref).applyUiConfig(repo.agent.readConfig('ui'));
  }

  Future<FluxRepository> get _repo => ref.read(fluxRepositoryProvider.future);

  /// Intent -> patch -> validation -> preview/diff. Nothing is applied
  /// until [applyPending] is called (PRD §17).
  Future<void> propose(String utterance) async {
    final repo = await _repo;
    final current = state.value;
    if (current == null) return;
    final intent = parseFluxIntent(utterance);
    if (intent == null) {
      state = AsyncData(
        current.copyWith(
          clearPending: true,
          lastMessage:
              'Flux belum paham permintaan itu. Coba misalnya: '
              '"address bar ke bawah, tab jadi carousel, tema gelap".',
        ),
      );
      return;
    }
    try {
      final before = repo.agent.readConfig('ui');
      final after = applyPatch(before, intent.patch);
      final issues = validateConfig(after);
      if (issues.isNotEmpty) {
        throw FluxXmlException(issues.join('; '));
      }
      state = AsyncData(
        current.copyWith(
          pending: FluxProposal(
            patch: intent.patch,
            summary: intent.summary,
            diff: diffConfigs(before, after),
            preview: previewUi(after),
          ),
          lastMessage: null,
        ),
      );
    } catch (e) {
      state = AsyncData(
        current.copyWith(clearPending: true, lastMessage: 'Patch ditolak: $e'),
      );
    }
  }

  void cancelPending() {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(current.copyWith(clearPending: true));
  }

  /// Applies the pending patch through the full agent workflow
  /// (apply -> verification -> commit). On failure the engine has
  /// already rolled back, and the error is surfaced here.
  Future<void> applyPending() async {
    final repo = await _repo;
    final current = state.value;
    final pending = current?.pending;
    if (current == null || pending == null) return;
    try {
      final result = repo.agent.runPatch(pending.patch);
      // Only ui.xml drives the browser chrome; other configs end here.
      final plan = pending.patch.configName == 'ui'
          ? await _syncToolbar(repo)
          : null;
      state = AsyncData(
        _readState(
          repo,
          plan: plan,
          message: result.hotReload
              ? 'Diterapkan dan UI dimuat ulang tanpa restart.'
              : 'Diterapkan. ${result.reloadReason ?? ''}',
        ),
      );
    } catch (e) {
      state = AsyncData(
        current.copyWith(
          clearPending: true,
          lastMessage: 'Gagal menerapkan: $e',
        ),
      );
    }
  }

  /// Applies a patch built outside the intent flow (the visual
  /// editor). The caller has already shown the diff and, for sensitive
  /// configs, the confirmation dialog — so [ConfigPatch.isSensitive]
  /// patches are confirmed by the time they arrive here. Returns a
  /// user-facing result message; throws on failure (the engine has
  /// already rolled back in that case).
  Future<String> applyExternalPatch(ConfigPatch patch) async {
    final repo = await _repo;
    final result = repo.agent.runPatch(
      patch,
      confirmedSensitive: patch.isSensitive,
    );
    final plan = patch.configName == 'ui' ? await _syncToolbar(repo) : null;
    final message = [
      result.hotReload
          ? 'Diterapkan dan dimuat ulang tanpa restart.'
          : 'Diterapkan. ${result.reloadReason ?? ''}',
      if (plan != null)
        'Toolbar: ${plan.applied.length} diterapkan, '
            '${plan.unsupported.length} belum didukung.',
    ].join(' ');
    final current = state.value;
    if (current != null) {
      state = AsyncData(_readState(repo, plan: plan, message: message));
    }
    return message;
  }

  Future<void> rollback(int historyId) async {
    final repo = await _repo;
    try {
      repo.agent.rollback(historyId);
      final plan = await _syncToolbar(repo);
      state = AsyncData(
        _readState(
          repo,
          plan: plan,
          message: 'Rollback ke #$historyId selesai, toolbar mengikuti.',
        ),
      );
    } catch (e) {
      final current = state.value;
      if (current != null) {
        state = AsyncData(current.copyWith(lastMessage: 'Rollback gagal: $e'));
      }
    }
  }

  Future<void> resetToDefaults() async {
    final repo = await _repo;
    await repo.resetUiToDefaults();
    final plan = await _syncToolbar(repo);
    state = AsyncData(
      _readState(
        repo,
        plan: plan,
        message: 'UI dikembalikan ke bawaan Flux, toolbar mengikuti.',
      ),
    );
  }

  // --- Profiles (PRD §15) ---

  /// The current setup as a shareable profile zip.
  Future<Uint8List> exportProfile(String name) async {
    final repo = await _repo;
    return repo.exportProfileBytes(
      name: name.trim().isEmpty ? 'Profil Flux' : name.trim(),
    );
  }

  /// Decode + validate an incoming profile zip. Throws
  /// [FluxProfileException] for structural problems.
  Future<ImportedProfilePreview> previewImport(List<int> bytes) async {
    final repo = await _repo;
    return repo.previewImport(bytes);
  }

  /// Applies a preview the user confirmed in the import dialog (that
  /// dialog is also the Sensitive confirmation when the profile carries
  /// privacy.xml). Afterwards the toolbar follows the imported ui.xml,
  /// like any other apply.
  Future<void> applyImportedProfile(ImportedProfilePreview preview) async {
    final repo = await _repo;
    final current = state.value;
    try {
      repo.applyImportedProfile(preview);
      final plan = preview.profile.configs.containsKey('ui')
          ? await _syncToolbar(repo)
          : null;
      state = AsyncData(
        _readState(
          repo,
          plan: plan,
          message:
              'Profil "${preview.profile.manifest.name}" diterapkan. '
              'Setiap konfigurasi masuk riwayat dan bisa di-rollback.',
        ),
      );
    } catch (e) {
      if (current != null) {
        state = AsyncData(
          current.copyWith(lastMessage: 'Impor profil gagal: $e'),
        );
      }
    }
  }
}

final fluxControllerProvider =
    AsyncNotifierProvider<FluxController, FluxUiState>(FluxController.new);
