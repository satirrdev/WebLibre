# Building

Flux builds like WebLibre (Flutter workspace, melos):

```bash
melos bootstrap
melos run build          # codegen
melos run build-browser  # release APKs (githubStable)
```

Requires a Flutter SDK and Android SDK — not bundled in this repo.
`packages/flux_core` is pure Dart: `dart test` inside that package runs
the engine tests without any Android tooling. Validate configs on any
machine with:

```bash
python3 flux/scripts/validate_configs.py
```
