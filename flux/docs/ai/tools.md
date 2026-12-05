# Agent Tools (PRD §16)

Documentation: `read_documentation`, `search_documentation`
Schema: `get_xml_schema`, `validate_xml`
Configuration: `read_config`, `create_config_patch`, `apply_config_patch`, `rollback_config`
UI: `inspect_ui`, `preview_ui`, `apply_ui_config`, `reload_ui`
Browser: `inspect_browser_state`, `get_tab_state`, `get_browser_settings`

Tools are the only way the agent can act. Tool definitions in code:
`agentTools` in `packages/flux_core/lib/src/agent.dart`.
