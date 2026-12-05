# FAQ

**Does Flux work without AI?** Yes. AI is a configurable subsystem; the
browser is fully functional with the agent disabled in `config/ai.xml`.

**Where do my API keys go?** Never in XML. Configs hold an `api-key-ref`;
the secret itself lives in Android Keystore (PRD §30A.9). Profile exports
exclude secrets by default.

**Can a website tell the agent what to do?** No. Web content is untrusted
data in the instruction hierarchy (PRD §19) and the tool executor checks
permissions independently of the model.

**Can I undo an agent change?** Yes — every applied change is a history
entry and can be rolled back (PRD §15).
