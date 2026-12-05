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

## Not done yet (next steps, in PRD phase order)

1. Wire `flux_core` into `apps/weblibre` (Riverpod providers + agent panel
   UI + hot-reload bridge to the live widget tree).
2. Shield stats UI and per-site privacy controls on top of Gecko.
3. Profile import/export zip implementation + UI editor (Phase 4).
4. Build & sign APK — needs Flutter + Android SDK on the build machine.
