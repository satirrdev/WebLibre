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
import 'package:flutter_mozilla_components/flutter_mozilla_components.dart'
    show TrackingProtectionPolicy;
import 'package:flux_core/flux_core.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:weblibre/features/flux/data/flux_repository.dart';
import 'package:weblibre/features/flux/domain/flux_controller.dart';
import 'package:weblibre/features/settings/presentation/controllers/save_settings.dart';
import 'package:weblibre/features/user/data/models/engine_settings.dart';

/// The Flux side of the Shield: the parsed `privacy.xml`. The browser
/// side (Gecko's Enhanced Tracking Protection policy and the
/// content-blocking database switch) lives in the engine settings and
/// is read/written by the Shield screen through the usual providers;
/// this controller keeps the two in sync when the user changes the
/// level from the Shield.
class FluxShieldState {
  const FluxShieldState({
    required this.shieldEnabled,
    required this.level,
    required this.trackersBlock,
    required this.adsBlock,
    required this.fingerprintingProtection,
    required this.telemetryEnabled,
    this.lastMessage,
  });

  final bool shieldEnabled;

  /// off | standard | strict (the Flux level names in privacy.xml)
  final String level;
  final bool trackersBlock;
  final bool adsBlock;
  final bool fingerprintingProtection;
  final bool telemetryEnabled;
  final String? lastMessage;

  FluxShieldState copyWith({String? lastMessage}) {
    return FluxShieldState(
      shieldEnabled: shieldEnabled,
      level: level,
      trackersBlock: trackersBlock,
      adsBlock: adsBlock,
      fingerprintingProtection: fingerprintingProtection,
      telemetryEnabled: telemetryEnabled,
      lastMessage: lastMessage ?? this.lastMessage,
    );
  }
}

class FluxShieldController extends AsyncNotifier<FluxShieldState> {
  @override
  Future<FluxShieldState> build() async {
    final repo = await ref.watch(fluxRepositoryProvider.future);
    return _read(repo);
  }

  FluxShieldState _read(FluxRepository repo, {String? message}) {
    final privacy = repo.agent.readConfig('privacy');
    bool attr(String element, String name, bool fallback) =>
        switch (privacy.find(element)?.attributes[name]) {
          'true' => true,
          'false' => false,
          _ => fallback,
        };
    return FluxShieldState(
      shieldEnabled: attr('shield', 'enabled', true),
      level: privacy.find('shield')?.attributes['level'] ?? 'standard',
      trackersBlock: attr('trackers', 'block', true),
      adsBlock: attr('ads', 'block', true),
      fingerprintingProtection: attr('fingerprinting', 'protection', true),
      telemetryEnabled: attr('telemetry', 'enabled', false),
      lastMessage: message,
    );
  }

  Future<FluxRepository> get _repo => ref.read(fluxRepositoryProvider.future);

  /// Changes the Shield level everywhere it lives. Privacy changes are
  /// Sensitive (PRD §18): the caller must have the user's confirmation
  /// first — the screen asks in a dialog — and [confirmed] says so.
  /// Without it, nothing is written and the refusal is the message.
  ///
  /// Writes, in order: the Flux `privacy.xml` through the agent
  /// workflow (validated, committed to history, rollback-able), then
  /// Gecko's policy through the engine-settings save controller, the
  /// same path the Privacy settings screen uses.
  Future<void> applyLevel({
    required String level,
    required bool confirmed,
  }) async {
    final repo = await _repo;
    final current = state.value;
    if (current == null) return;
    if (!confirmed) {
      state = AsyncData(
        current.copyWith(
          lastMessage: 'Perubahan privasi butuh konfirmasi dulu (Sensitive).',
        ),
      );
      return;
    }

    final enabled = level != 'off';
    final policy = switch (level) {
      'off' => TrackingProtectionPolicy.none,
      'strict' => TrackingProtectionPolicy.strict,
      _ => TrackingProtectionPolicy.recommended,
    };

    try {
      repo.agent.runPatch(
        ConfigPatch(
          configName: 'privacy',
          label: 'Shield level: $level',
          changes: [
            ConfigChange(
              path: 'shield',
              attribute: 'enabled',
              value: '$enabled',
            ),
            ConfigChange(path: 'shield', attribute: 'level', value: level),
            ConfigChange(
              path: 'trackers',
              attribute: 'block',
              value: '$enabled',
            ),
          ],
        ),
        confirmedSensitive: true,
      );
      await ref
          .read(saveEngineSettingsControllerProvider.notifier)
          .save(
            (settings) => settings.copyWith.trackingProtectionPolicy(policy),
          );
      state = AsyncData(_read(repo, message: 'Level Shield sekarang: $level.'));
    } catch (e) {
      state = AsyncData(
        current.copyWith(lastMessage: 'Gagal mengubah Shield: $e'),
      );
    }
  }

  /// Turns Gecko's content-blocking statistics recording on or off
  /// (the database the Shield's numbers come from). Also Sensitive:
  /// the screen confirms first, like [applyLevel].
  Future<void> setRecording({
    required bool enabled,
    required bool confirmed,
  }) async {
    final current = state.value;
    if (current == null) return;
    if (!confirmed) {
      state = AsyncData(
        current.copyWith(
          lastMessage: 'Perubahan privasi butuh konfirmasi dulu (Sensitive).',
        ),
      );
      return;
    }
    await ref
        .read(saveEngineSettingsControllerProvider.notifier)
        .save(
          (settings) => settings.copyWith.useContentBlockingDatabase(enabled),
        );
    state = AsyncData(
      current.copyWith(
        lastMessage: enabled
            ? 'Pencatatan statistik Shield dinyalakan.'
            : 'Pencatatan statistik Shield dimatikan. Angka lama tetap tersimpan sampai riwayat dihapus.',
      ),
    );
  }
}

final fluxShieldControllerProvider =
    AsyncNotifierProvider<FluxShieldController, FluxShieldState>(
      FluxShieldController.new,
    );
