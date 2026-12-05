---
component: tabs
version: 1
supports:
  - grid
  - list
  - carousel
---

# Components (Registry, PRD §28)

| component | attributes |
|---|---|
| address-bar | position, floating, style, visible |
| navigation | position, back, forward, reload, visible |
| tabs | style (list/grid/carousel), position, animation, visible |
| web-content | visible |
| ai-agent | position, style, visible |
| status-bar | visible |
| bookmark-button | visible |
| download-button | visible |
| theme | ref, name |
| layout | type (stack) |
| animation | duration, easing |

The agent may only use registered components and allowed values; the
registry in code is `packages/flux_core/lib/src/component_registry.dart`.
