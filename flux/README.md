# Flux Browser — implementation of the Flux PRD on top of WebLibre

> **Browser yang dapat diprogram oleh manusia maupun AI.**
> Base: WebLibre (GeckoView, AGPL-3.0) · Platform: Android ·
> Liquid Glass UI · Declarative XML config · AI Agent with validated tools.

This folder plus `packages/flux_core/` is the Flux layer. Upstream
WebLibre code is untouched, so upstream updates remain mergeable
(see `docs/development/upstream.md`).

## What's implemented (MVP foundation)

| PRD | Status |
|---|---|
| §4 Browser foundation (GeckoView, tabs, downloads, history, bookmarks, extensions, PWA) | From WebLibre, unchanged |
| §5 Liquid Glass UI | Default `glass` theme in `config/themes/glass.xml`, all values config-driven |
| §6 Agent-driven browser | `FluxAgent` workflow in `packages/flux_core` (read → patch → validate → preview → diff → approval → apply → hot reload → verify → commit) |
| §7-§9 XML config system | `config/` — browser, ui, privacy, ai, gestures, downloads, tabs + themes |
| §10/§29 XML security | Allowlist + denied elements (`execute/shell/script/native/eval/command`), no DTD/ENTITY, parser rejects processing instructions |
| §11 XML schema | `schema/` — ui, browser, privacy, ai, gestures XSD v1 |
| §12 Versioning & migration | `version="1"` on every config + migration hook in the engine |
| §13 Hot reload | Reload decision per config; restart-required changes must explain why |
| §14 Preview | ASCII preview + config diff before apply |
| §15 Rollback | Config history with atomic writes; rollback restores the exact previous text |
| §16-§18 Agent tools & permissions | The 15 PRD tools, Read/Modify/Sensitive levels, executor-side checks, `privacy.xml` is Sensitive |
| §19 Prompt injection | Instruction hierarchy; web content can never instruct the agent |
| §20-§21 Documentation system | `docs/` tree (user, developer, agent), searchable by the agent, offline |
| §22 Privacy Shield | `config/privacy.xml` (trackers/ads/malicious/fingerprinting/cookies/filter lists); blocking itself runs in Gecko/WebLibre |
| §23 Agent UI | Entry points & panel contract documented in `docs/ai/agent.md`; native UI wiring is the next integration step |
| §24 Profiles | `config/profiles/` — default, minimal, developer, reading, gaming |
| §25 Import/export | Profile zip layout documented; import is validate-first, secrets excluded |
| §26 User themes | Same XML shape as built-in themes, previewable |
| §28 Component registry | `component_registry.dart` — agent may only use registered components/attributes/values |
| §30/§30A AI providers | Provider-agnostic adapters: OpenAI-compatible, Anthropic-compatible, local/custom endpoints, multi-model routing, capability sets, Keystore refs only (no plaintext keys) |
| §31-§34 Local AI, performance, offline, privacy | Local provider supported; browser works with AI disabled; no telemetry by default (WebLibre) |

## Verify it here

```bash
python3 flux/scripts/validate_configs.py   # 29 configs vs XSD + security rules
cd packages/flux_core && dart test         # engine unit tests (needs Dart SDK)
```

## App wiring (done, second pass)

`flux_core` is wired into `apps/weblibre`:

- `flux_core` is a path dependency of the app; the default configs and
  docs are bundled as assets under `apps/weblibre/assets/flux/`.
- `lib/features/flux/data/flux_repository.dart` seeds the bundled
  configs into the app support directory (`flux/*.xml`, atomic writes)
  and loads the bundled docs for the agent's documentation search.
- `lib/features/flux/domain/flux_controller.dart` is a Riverpod
  `AsyncNotifier`: propose (intent → patch → validate → diff/preview)
  and apply (agent workflow → commit) plus rollback and reset. Widgets
  watching it rebuild on apply — that rebuild is the hot reload.
- `lib/features/flux/presentation/flux_agent_screen.dart` is the agent
  panel (PRD §23): live Liquid Glass chrome preview, intent input,
  preview/diff/risk card with Apply, config history with rollback.
- Reachable in the app at **Settings → Flux Agent**
  (`/settings/flux_agent`, route hand-registered in `routes.g.dart`
  following the generated pattern; the source declaration in
  `routes.settings.dart` makes the next codegen reproduce it).
- A deterministic Indonesian/English intent parser lives in flux_core
  (`parseFluxIntent`, tested) so the panel works fully offline; an LLM
  provider's patch would flow through the same validate/preview/apply
  path.

Verified here: flux_core `dart analyze` clean, tests pass (21/21
after the profile pass), all app files pass `dart format` parsing.
The first full Flutter compile of the app runs in GitHub Actions
(workflow `flux-apk.yml` on the fork, branch `flux`); the local
machine built everything up to the gomobile runtime AAR but its
Gradle daemon would not stay connected, so CI is the verified path.
Toolbar consumption of the Flux UI config is the third pass below.

## Toolbar mapping (done, third pass)

`ui.xml` now drives WebLibre's real browser chrome. The translation is a
pure, tested function in flux_core (`planFluxToolbar`, 16/16 tests) and
the app-side `FluxToolbarBridge` performs the writes through the same
paths the settings UI uses, so the browser re-renders live:

| Flux ui.xml | WebLibre |
|---|---|
| address-bar / tabs position (top/bottom/left/right) | `GeneralSettings.tabBarPosition` (the WebLibre tab bar includes the address bar) |
| theme dark / light | `GeneralSettings.themeMode` |
| tabs.style list / grid | `TabsViewModeController` (tab view list/grid) |
| navigation visible + back/forward/reload | contextual toolbar button visibility (`ToolbarButtonLayout.setVisibility`) |

Applied on Apply, Rollback and Reset in the Flux panel — never on load,
so opening the panel cannot overwrite the user's existing WebLibre
settings. The panel reports what landed and what did not.

Honestly unsupported (reported in the panel, never faked):
`tabs.style=carousel` (tab view offers list/grid/tree),
`address-bar.floating=true` (WebLibre bars are docked),
`theme=glass` as a browser theme (ThemeMode is system/light/dark; glass
styling stays on Flux surfaces), a tabs position separate from the
address bar (one bar in WebLibre), and the ai-agent/status-bar
components (Flux surfaces only for now).

## Flux Shield UI (done, fourth pass)

**Settings → Flux Shield** (`/settings/flux_shield`), kept deliberately
simple per PRD §22:

- Real numbers only: Gecko's content-blocking statistics
  (`trackerStatisticsProvider`) — total blocked since recording started,
  the last-7-days total, and per-category counts (tracking content,
  social trackers, fingerprinting, cross-site cookies, cryptominers,
  redirect trackers) with the same bucketing WebLibre uses itself.
- No invented figures: ads are blocked by uBlock Origin, which exposes
  no counter here, and Safe Browsing has no separate count — the screen
  says so in plain text instead of showing fake "Ads/Malicious" numbers.
- Controls are real and two-way: the ETP level (Off / Standard /
  Strict) writes Gecko's `TrackingProtectionPolicy` through the engine
  settings save controller *and* patches Flux `privacy.xml` through the
  agent workflow. Privacy changes are Sensitive (PRD §18): a
  confirmation dialog always comes first, the patch is committed to
  history and can be rolled back. The statistics-recording switch maps
  to Gecko's `useContentBlockingDatabase`, also confirmed.
- Current `privacy.xml` values are shown as chips so the Flux config
  and the browser state can be compared at a glance.
- Per-site controls stay where WebLibre already has them: the tracking
  protection panel on the address bar while browsing.

## Profile import/export (done, fifth pass)

PRD §15, in the Flux Agent screen:

- **Export** bundles the current shareable configs (ui, browser,
  privacy, gestures, downloads, tabs) plus a generated `manifest.xml`
  into one zip and hands it to the system share sheet. `ai.xml` is
  never exported — profiles carry no provider endpoints and no
  credentials.
- **Import** is defensive, because profiles come from other people:
  zip entry-count (16) and total-size (2 MB) caps, absolute/`..` paths
  rejected, an allowlist of file names, UTF-8 only, and every config
  must pass the engine validator. The preview dialog shows the manifest
  and a per-config diff before anything is applied; invalid profiles
  cannot be applied at all.
- Applying commits each config through history under the profile's
  name, so an import can be rolled back config by config, and the
  toolbar bridge re-syncs when the profile carries a ui.xml. A profile
  containing privacy.xml is Sensitive: the dialog says so and pressing
  Apply is the confirmation.
- The zip/manifest logic is pure Dart in flux_core (`profile.dart`,
  tested: roundtrip, ai.xml exclusion, traversal rejection, unknown
  entries, broken configs reported).

## App identity (sixth pass)

The fork ships as **Flux**: launcher name from the per-track `appName`
manifest placeholder (stable/alpha "Flux", Impeller comparison builds
"Flux (Impeller)") and `applicationId` exactly `id.satirr.flux` (the
alpha track's `.alpha` suffix was dropped on purpose). The Kotlin
namespace stays `eu.weblibre.gecko` — internal only.

## Not done yet

1. A visual UI editor for configs (Phase 4's editor half).
