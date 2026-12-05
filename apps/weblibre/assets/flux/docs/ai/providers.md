# AI Providers (PRD §30A)

Provider-agnostic by design. Supported adapter types:

- `openai-compatible` — any endpoint implementing
  `POST /v1/chat/completions` (and `/v1/responses`); not just api.openai.com.
- `anthropic-compatible` — `POST /v1/messages`, format differences handled
  by the adapter.
- `local` — on-device / localhost / LAN inference servers. HTTP localhost
  endpoints configured deliberately by the user are allowed.
- `custom` — user-defined gateway/proxy/router.

Per provider: endpoint, model, api-key-ref (Keystore, never plaintext),
temperature, timeout, retry policy. Agent routing can use different
primary/fast/reasoning/fallback models. Capabilities (streaming,
tool-calling, vision, reasoning, structured output, json mode,
long-context) are detected per adapter and the workflow adapts — if a
model lacks tool calling, Flux falls back to a safe patch-from-text flow.
Streaming status in the UI reflects real tool/action states only.
Browser data is never sent to a provider by default; remote AI is opt-in.
