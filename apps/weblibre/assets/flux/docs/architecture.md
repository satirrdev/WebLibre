# Architecture

```text
Flux
├── Browser Engine — GeckoView (via WebLibre / flutter_mozilla_components)
├── Browser Core — Tabs, Navigation, Downloads, History, Bookmarks (WebLibre)
├── Privacy Shield — ad/tracker/malicious blocking, per-site controls
├── UI Runtime — XML Parser, Component Registry, Theme Engine, Hot Reload
├── Configuration Engine — Schema, Validator, Migration, Diff, Rollback
├── AI Agent — Planner, Documentation Search, Tool Executor, Permission Layer, Verification
└── Documentation — User Docs, Developer Docs, Agent Docs (this tree)
```

The agent/AI/config engine lives in `packages/flux_core` (pure Dart, no
Flutter dependencies) so it is unit-testable on any host and reusable from
the app, tests, and tooling. XML is declarative only: no code execution,
no shell, no native calls (PRD §10, §29).
