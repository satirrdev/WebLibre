#!/usr/bin/env python3
"""Flux config validator (PRD §11, §29).

Validates every Flux XML config against its XSD, and enforces the XML
security model independently of the schema:
  - denied elements: execute, shell, script, native, eval, command
  - no DTD / ENTITY (XXE) declarations
  - no plaintext api-key attribute (only api-key-ref is allowed, PRD §30A.9)

Usage: python3 flux/scripts/validate_configs.py [flux_dir]
Exit code 0 = all valid, 1 = failures.
"""
import sys
from pathlib import Path
from lxml import etree

DENIED = {"execute", "shell", "script", "native", "eval", "command"}

ROOT_TO_SCHEMA = {
    "browser-ui": "ui-v1.xsd",
    "theme": "ui-v1.xsd",
    "browser": "browser-v1.xsd",
    "privacy": "privacy-v1.xsd",
    "ai": "ai-v1.xsd",
    "provider": "ai-v1.xsd",
    "gestures": "gestures-v1.xsd",
    # files without a dedicated XSD yet are security-checked only
    "downloads": None,
    "tabs": None,
    "profile": None,
}


def local(tag: str) -> str:
    return tag.rsplit("}", 1)[-1] if "}" in tag else tag


def check_file(path: Path, schemas: dict) -> list[str]:
    errors = []
    raw = path.read_bytes()
    if b"<!DOCTYPE" in raw or b"<!ENTITY" in raw:
        errors.append("DTD/ENTITY declarations are forbidden (XXE protection)")
    try:
        tree = etree.fromstring(raw)  # noqa: S320 - DTD already rejected above
    except etree.XMLSyntaxError as e:
        return [f"XML parse error: {e}"]
    for el in tree.iter():
        name = local(el.tag)
        if name in DENIED:
            errors.append(f"denied element <{name}> (PRD §29 allowlist)")
        if "api-key" in el.attrib:
            errors.append("plaintext 'api-key' attribute forbidden; use api-key-ref (PRD §30A.9)")
    root_name = local(tree.tag)
    schema_name = ROOT_TO_SCHEMA.get(root_name)
    if schema_name is None and root_name in ROOT_TO_SCHEMA:
        pass  # security-checked only
    elif schema_name is None:
        errors.append(f"unknown root element <{root_name}>: not in allowlist registry")
    else:
        schema = schemas[schema_name]
        if not schema.validate(tree):
            for err in schema.error_log:
                errors.append(f"XSD {schema_name}: {err.message.strip()}")
    return errors


def main() -> int:
    flux_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
    schemas = {}
    for xsd in sorted((flux_dir / "schema").glob("*.xsd")):
        schemas[xsd.name] = etree.XMLSchema(etree.parse(str(xsd)))
    files = sorted((flux_dir / "config").rglob("*.xml"))
    failed = 0
    for f in files:
        errs = check_file(f, schemas)
        rel = f.relative_to(flux_dir)
        if errs:
            failed += 1
            print(f"FAIL {rel}")
            for e in errs:
                print(f"     - {e}")
        else:
            print(f"OK   {rel}")
    print(f"\n{len(files) - failed}/{len(files)} files valid")
    return 1 if failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
