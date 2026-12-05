/// Mapping from a Flux `ui.xml` tree to the concrete browser-chrome
/// settings of the host browser (WebLibre). Pure and host-agnostic: the
/// plan speaks in plain values, and the app-side bridge translates them
/// to WebLibre types:
///
/// - tabBarPosition -> GeneralSettings.tabBarPosition
///   (WebLibre's tab bar *includes* the address bar, so the Flux
///   address-bar position and the tab-bar position are one setting.)
/// - tabsViewMode -> TabsViewModeController (list/grid)
/// - buttonVisibility -> contextual toolbar buttons back/forward/reload
/// - themeMode -> GeneralSettings.themeMode (dark/light)
///
/// Anything the host cannot express lands in [FluxToolbarPlan.unsupported]
/// with a reason — it is never silently dropped or faked. Things that
/// only concern Flux's own surfaces land in [FluxToolbarPlan.fluxOnly].
library;

import 'xml_node.dart';

class FluxToolbarPlan {
  FluxToolbarPlan({
    this.tabBarPosition,
    this.themeMode,
    this.tabsViewMode,
    Map<String, bool>? buttonVisibility,
    List<String>? applied,
    List<String>? unsupported,
    List<String>? fluxOnly,
  }) : buttonVisibility = buttonVisibility ?? {},
       applied = applied ?? [],
       unsupported = unsupported ?? [],
       fluxOnly = fluxOnly ?? [];

  /// top | bottom | left | right
  String? tabBarPosition;

  /// dark | light
  String? themeMode;

  /// list | grid
  String? tabsViewMode;

  /// ToolbarButtonId name -> visible (back, forward, reload)
  final Map<String, bool> buttonVisibility;

  /// Human-readable list of what will change in the host browser.
  final List<String> applied;

  /// Flux settings the host browser cannot express, with reasons.
  final List<String> unsupported;

  /// Settings that apply to Flux surfaces only (not browser chrome).
  final List<String> fluxOnly;

  bool get hasChanges =>
      tabBarPosition != null ||
      themeMode != null ||
      tabsViewMode != null ||
      buttonVisibility.isNotEmpty;
}

FluxToolbarPlan planFluxToolbar(XmlNode ui) {
  final plan = FluxToolbarPlan();
  final layout = ui.find('layout');
  if (layout == null) {
    plan.unsupported.add('ui.xml has no <layout>: nothing to map');
    return plan;
  }

  bool? boolAttr(XmlNode? node, String name) =>
      switch (node?.attributes[name]) {
        'true' => true,
        'false' => false,
        _ => null,
      };

  // --- Address bar / tab bar position (one bar in WebLibre) ---
  final addressBar = layout.find('address-bar');
  final tabs = layout.find('tabs');
  final barPosition =
      addressBar?.attributes['position'] ?? tabs?.attributes['position'];
  if (barPosition != null) {
    if (['top', 'bottom', 'left', 'right'].contains(barPosition)) {
      plan.tabBarPosition = barPosition;
      plan.applied.add('tab bar (incl. address bar) position = $barPosition');
    } else {
      plan.unsupported.add(
        'address-bar.position=$barPosition: not a tab bar edge',
      );
    }
    final tabsPosition = tabs?.attributes['position'];
    if (addressBar?.attributes['position'] != null &&
        tabsPosition != null &&
        tabsPosition != barPosition) {
      plan.unsupported.add(
        'tabs.position=$tabsPosition separate from the address bar: '
        'WebLibre renders one tab bar that includes the address bar',
      );
    }
  }
  if (boolAttr(addressBar, 'floating') == true) {
    plan.unsupported.add(
      'address-bar.floating=true: WebLibre bars are docked, not floating',
    );
  }
  final barStyle = addressBar?.attributes['style'];
  if (barStyle != null) {
    plan.fluxOnly.add('address-bar.style=$barStyle applies to Flux surfaces');
  }

  // --- Tabs style -> tab view mode ---
  final tabsStyle = tabs?.attributes['style'];
  if (tabsStyle != null) {
    switch (tabsStyle) {
      case 'list':
        plan.tabsViewMode = 'list';
        plan.applied.add('tab view mode = list');
      case 'grid':
        plan.tabsViewMode = 'grid';
        plan.applied.add('tab view mode = grid');
      default:
        plan.unsupported.add(
          'tabs.style=$tabsStyle: WebLibre tab view offers list/grid/tree only',
        );
    }
  }
  if (boolAttr(tabs, 'animation') != null) {
    plan.fluxOnly.add('tabs.animation applies to Flux surfaces');
  }

  // --- Navigation -> contextual toolbar buttons ---
  final navigation = layout.find('navigation');
  if (navigation != null) {
    final navVisible = boolAttr(navigation, 'visible') ?? true;
    for (final button in ['back', 'forward', 'reload']) {
      final explicit = boolAttr(navigation, button);
      final visible = navVisible && (explicit ?? true);
      // Only record a change when the config actually says something:
      // the element being present with defaults still counts as intent,
      // because the editor writes the full row from the stored configs.
      plan.buttonVisibility[button] = visible;
    }
    plan.applied.add(
      'contextual toolbar buttons back/forward/reload visibility = '
      '${plan.buttonVisibility.values.map((v) => v ? 'on' : 'off').join('/')}',
    );
  }

  // --- Theme ---
  final themeRef = ui.find('theme')?.attributes['ref'];
  if (themeRef != null) {
    switch (themeRef) {
      case 'dark':
        plan.themeMode = 'dark';
        plan.applied.add('browser theme mode = dark');
      case 'light':
        plan.themeMode = 'light';
        plan.applied.add('browser theme mode = light');
      default:
        plan.unsupported.add(
          'theme=$themeRef: WebLibre theme mode offers system/light/dark; '
          'the Flux "$themeRef" styling stays on Flux surfaces',
        );
        plan.fluxOnly.add('theme=$themeRef applies to Flux surfaces');
    }
  }

  // --- Flux-only components ---
  if (layout.find('ai-agent') != null) {
    plan.fluxOnly.add(
      'ai-agent: no agent button in the browser chrome yet, panel only',
    );
  }
  if (layout.find('status-bar') != null) {
    plan.fluxOnly.add('status-bar applies to Flux surfaces');
  }

  return plan;
}
