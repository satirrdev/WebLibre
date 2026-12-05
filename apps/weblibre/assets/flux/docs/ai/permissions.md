# Agent Permissions (PRD §18-§19)

- **Read**: docs, schema, config, UI state.
- **Modify**: create patches, change UI, change browser settings.
- **Sensitive** (explicit confirmation required): privacy settings,
  permissions, extension permissions, deleting data, security-sensitive
  configuration. In Flux, any patch to `privacy.xml` is Sensitive.

Hierarchy: System Policy > User Instruction > Agent Tools > Web Content.
Web pages are untrusted input and can never instruct the agent; the tool
executor re-checks permissions independently of the model.
