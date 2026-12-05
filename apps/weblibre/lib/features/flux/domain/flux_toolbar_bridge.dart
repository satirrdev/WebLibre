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
import 'package:flutter/material.dart';
import 'package:flux_core/flux_core.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:weblibre/features/geckoview/features/browser/features/contextual_toolbar/data/providers/toolbar_button_configs.dart';
import 'package:weblibre/features/geckoview/features/browser/features/contextual_toolbar/domain/entities/toolbar_config_location.dart';
import 'package:weblibre/features/geckoview/features/browser/presentation/controllers/tab_view_controllers.dart';
import 'package:weblibre/features/settings/presentation/controllers/save_settings.dart';
import 'package:weblibre/features/user/data/models/general_settings.dart';

/// The outcome of pushing a Flux ui.xml into the real browser chrome:
/// the translation [plan] plus any [warnings] from steps that could
/// not be carried out. A warning never means the config itself failed
/// — the config commit is the controller's job and happens first.
class FluxToolbarSyncResult {
  const FluxToolbarSyncResult({required this.plan, this.warnings = const []});

  final FluxToolbarPlan plan;
  final List<String> warnings;
}

/// Applies a Flux `ui.xml` tree to WebLibre's real browser chrome.
///
/// The translation itself is pure and tested in flux_core
/// ([planFluxToolbar]); this bridge only performs the writes, each
/// through the same path the settings UI uses, so the browser picks
/// the change up live (its providers watch the settings) — the hot
/// reload:
///
/// - back/forward/reload visibility: [ToolbarButtonLayout.setVisibility]
///   on the contextual toolbar, which writes through its repository.
/// - tab view mode: [TabsViewModeController.set].
/// - tab bar position + theme mode: one save through
///   [SaveGeneralSettingsController], which lands in the profile
///   (or the onboarding draft, like any settings edit).
///
/// Steps run in that order on purpose, and each is isolated: the
/// button-layout provider races its own store (an edit awaited while
/// a settings save rebuilds the provider dies with "Cannot use the
/// Ref ... after it has been disposed", seen on device when applying
/// a theme-only patch). Doing the buttons first, pre-warming their
/// store, and catching per-step failures keeps a chrome-sync problem
/// from ever failing — or misreporting — the config apply itself.
/// Settings the plan marks unsupported stay in the plan untouched;
/// callers surface them instead of pretending.
class FluxToolbarBridge {
  FluxToolbarBridge(this.ref);

  final Ref ref;

  Future<FluxToolbarSyncResult> applyUiConfig(XmlNode ui) async {
    final plan = planFluxToolbar(ui);
    final warnings = <String>[];

    if (plan.buttonVisibility.isNotEmpty) {
      try {
        const location = ToolbarConfigLocation.contextual;
        // Pre-warm the store so the layout provider's own edit path
        // finds its data ready instead of awaiting (and racing a
        // rebuild) in the middle of the edit.
        await ref.read(toolbarButtonConfigsProvider(location).future);
        final layout = ref.read(
          toolbarButtonLayoutProvider(location).notifier,
        );
        for (final entry in plan.buttonVisibility.entries) {
          await layout.setVisibility(entry.key, visible: entry.value);
        }
      } catch (e) {
        warnings.add('visibilitas tombol toolbar: $e');
      }
    }

    final tabsMode = switch (plan.tabsViewMode) {
      'list' => TabsViewMode.list,
      'grid' => TabsViewMode.grid,
      _ => null,
    };
    if (tabsMode != null) {
      try {
        ref.read(tabsViewModeControllerProvider.notifier).set(tabsMode);
      } catch (e) {
        warnings.add('mode tampilan tab: $e');
      }
    }

    final position = switch (plan.tabBarPosition) {
      'top' => TabBarPositionSetting.top,
      'bottom' => TabBarPositionSetting.bottom,
      'left' => TabBarPositionSetting.left,
      'right' => TabBarPositionSetting.right,
      _ => null,
    };
    final themeMode = switch (plan.themeMode) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      _ => null,
    };
    if (position != null || themeMode != null) {
      try {
        await ref.read(saveGeneralSettingsControllerProvider.notifier).save((
          current,
        ) {
          var next = current;
          if (position != null) {
            next = next.copyWith.tabBarPosition(position);
          }
          if (themeMode != null) {
            next = next.copyWith.themeMode(themeMode);
          }
          return next;
        });
      } catch (e) {
        warnings.add('posisi tab bar/tema: $e');
      }
    }

    return FluxToolbarSyncResult(plan: plan, warnings: warnings);
  }
}
