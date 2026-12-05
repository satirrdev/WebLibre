# Flux Agent

The agent translates user intent into validated config changes
(PRD §6, §17):

```text
User Request -> Intent -> Documentation Search -> Read Current State ->
Generate Patch -> Schema Validation -> Runtime Validation -> Preview ->
Diff -> Approval -> Apply -> Hot Reload -> Verification -> Commit
```

On any error after apply, the change is rolled back automatically.
Agent UI entry points: floating button, address bar, context menu, tab
menu, long press, optional voice input (PRD §23). The agent panel shows
intent, affected configs, changes, risk level, preview and approval state.
