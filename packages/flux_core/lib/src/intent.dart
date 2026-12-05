/// Deterministic intent parsing (PRD §17, first step).
///
/// This is the offline, model-free fallback: common Indonesian and
/// English customization phrases map directly to config patches. When a
/// remote/local LLM is configured, its proposed patch goes through the
/// exact same validation, preview and approval flow — the parser is a
/// convenience, never a bypass.
library;

import 'config_engine.dart';

class FluxIntent {
  FluxIntent({required this.patch, required this.summary});
  final ConfigPatch patch;
  final String summary;
}

/// Parses [utterance] into a ui [ConfigPatch], or returns null when the
/// request is not understood. Matching is deliberately conservative:
/// unknown requests produce no patch instead of a guessed one.
FluxIntent? parseFluxIntent(String utterance) {
  final t = utterance.toLowerCase();
  final changes = <ConfigChange>[];
  final notes = <String>[];

  bool has(List<String> words) => words.any(t.contains);

  // Address bar position
  if (has([
    'address bar ke bawah',
    'address bar di bawah',
    'address bar to the bottom',
    'move address bar down',
    'bar ke bawah',
  ])) {
    changes.add(
      ConfigChange(
        path: 'layout/address-bar',
        attribute: 'position',
        value: 'bottom',
      ),
    );
    notes.add('address-bar.position = bottom');
  } else if (has([
    'address bar ke atas',
    'address bar di atas',
    'address bar to the top',
    'move address bar up',
    'bar ke atas',
  ])) {
    changes.add(
      ConfigChange(
        path: 'layout/address-bar',
        attribute: 'position',
        value: 'top',
      ),
    );
    notes.add('address-bar.position = top');
  }

  // Tabs style
  for (final style in ['carousel', 'grid', 'list']) {
    if (t.contains('tab') && t.contains(style)) {
      changes.add(
        ConfigChange(path: 'layout/tabs', attribute: 'style', value: style),
      );
      notes.add('tabs.style = $style');
    }
  }

  // Navigation visibility
  if (has([
    'sembunyikan navigation',
    'sembunyikan navigasi',
    'hide navigation',
    'hide the navigation',
  ])) {
    changes.add(
      ConfigChange(
        path: 'layout/navigation',
        attribute: 'visible',
        value: 'false',
      ),
    );
    notes.add('navigation.visible = false');
  } else if (has([
    'tampilkan navigation',
    'tampilkan navigasi',
    'show navigation',
    'show the navigation',
  ])) {
    changes.add(
      ConfigChange(
        path: 'layout/navigation',
        attribute: 'visible',
        value: 'true',
      ),
    );
    notes.add('navigation.visible = true');
  }

  // Agent visibility
  if (has(['sembunyikan ai', 'sembunyikan agent', 'hide agent', 'hide ai'])) {
    changes.add(
      ConfigChange(
        path: 'layout/ai-agent',
        attribute: 'visible',
        value: 'false',
      ),
    );
    notes.add('ai-agent.visible = false');
  }

  // Theme
  final themes = {
    'glass': ['tema glass', 'tema kaca', 'glass theme', 'liquid glass'],
    'dark': ['tema gelap', 'dark theme', 'tema dark', 'midnight'],
    'light': ['tema terang', 'light theme', 'tema light'],
  };
  themes.forEach((theme, phrases) {
    if (has(phrases)) {
      changes.add(ConfigChange(path: 'theme', attribute: 'ref', value: theme));
      notes.add('theme = $theme');
    }
  });

  // Minimalist preset (PRD §37 example)
  if (has(['minimalis', 'minimalist', 'minimal'])) {
    if (!changes.any((c) => c.path == 'layout/address-bar')) {
      changes.add(
        ConfigChange(
          path: 'layout/address-bar',
          attribute: 'position',
          value: 'bottom',
        ),
      );
      notes.add('address-bar.position = bottom');
    }
    if (!changes.any((c) => c.path == 'layout/navigation')) {
      changes.add(
        ConfigChange(
          path: 'layout/navigation',
          attribute: 'visible',
          value: 'false',
        ),
      );
      notes.add('navigation.visible = false');
    }
  }

  if (changes.isEmpty) return null;
  return FluxIntent(
    patch: ConfigPatch(
      configName: 'ui',
      label: utterance.trim(),
      changes: changes,
    ),
    summary: notes.join(', '),
  );
}
