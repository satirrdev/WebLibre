# UI XML Schema

Schema: `flux/schema/ui-v1.xsd`. Root: `<browser-ui version="1">`.
Children of `<layout type="stack">` must be registered components
(see components.md). Invalid configs are rejected, never partially applied.
