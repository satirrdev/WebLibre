# Developer Architecture

See docs/architecture.md. Boundaries that must not be crossed:
XML -> typed API + permission layer only; agent -> tools only;
provider adapters -> AiProvider interface only. GeckoView stays behind
WebLibre's flutter_mozilla_components package.
