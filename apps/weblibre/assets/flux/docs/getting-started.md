# Getting Started — Flux Browser

Flux is a WebLibre-based Android browser you can reprogram by talking to
its agent. The browser itself always works without AI (PRD §30A.11, §33).

1. Browse normally — tabs, downloads, history, bookmarks come from WebLibre.
2. Open the agent (floating button, address bar, or long-press).
3. Say what you want changed, e.g. "Pindahkan address bar ke bawah."
4. Review the preview + diff, approve, and Flux hot-reloads the UI.
5. Changed your mind? Open Config History and rollback.

Power users can edit the XML in `flux/config/` by hand; every file is
validated against `flux/schema/` before it is applied.
