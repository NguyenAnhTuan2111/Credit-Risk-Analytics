"""Run from any directory with jsonschema installed and Microsoft schema access."""
from functools import lru_cache
import json
import re
import sys
from pathlib import Path
from urllib.request import urlopen
from jsonschema import Draft7Validator
from referencing import Registry, Resource
from referencing.jsonschema import DRAFT7

root = Path(__file__).resolve().parent
@lru_cache(None)
def fetch(url):
    if not url.startswith("https://developer.microsoft.com/json-schemas/"):
        raise ValueError(url)
    with urlopen(url, timeout=25) as response:
        return json.load(response)

registry = Registry(retrieve=lambda uri: Resource.from_contents(fetch(uri), default_specification=DRAFT7))
offline = "--offline" in sys.argv
project = root / "CreditRiskAnalytics.pbip"
report = root / json.loads(project.read_text())["artifacts"][0]["report"]["path"]
pointer = report / "definition.pbir"
model = report / json.loads(pointer.read_text())["datasetReference"]["byPath"]["path"]
if (model / "model.bim").exists():
    bim = json.loads((model / "model.bim").read_text(encoding="utf-8"))
    tables = {t["name"]: t for t in bim["model"]["tables"]}
    relationships = bim["model"]["relationships"]
else:
    tables = {}
    for path in (model / "definition" / "tables").glob("*.tmdl"):
        content = path.read_text(encoding="utf-8-sig")
        def name(pattern):
            match = re.search(pattern, content, re.MULTILINE)
            return (match.group(1) or match.group(2)) if match else None
        table_name = name(r"^table (?:'([^']+)'|([^\r\n]+))")
        fields = {}
        for plural, kind in (("columns", "column"), ("measures", "measure")):
            matches = re.findall(r"^\t" + kind + r" (?:'([^']+)'|([^=\r\n]+))", content, re.MULTILINE)
            fields[plural] = [{"name": (a or b).strip()} for a, b in matches]
        tables[table_name] = fields
    relationships = []
    rel_text = (model / "definition" / "relationships.tmdl").read_text(encoding="utf-8-sig")
    for block in re.split(r"(?m)^relationship ", rel_text)[1:]:
        rel = {}
        for side in ("from", "to"):
            match = re.search(r"(?m)^\s*" + side + r"Column:\s*(?:'([^']+)'|([^.'\r\n]+))\.(?:'([^']+)'|([^\r\n]+))", block)
            if not match:
                raise ValueError(f"Could not parse {side} endpoint: {block}")
            rel[side + "Table"] = (match.group(1) or match.group(2)).strip()
            rel[side + "Column"] = (match.group(3) or match.group(4)).strip()
        relationships.append(rel)
def check(table, field, kind):
    assert field in {x["name"] for x in tables[table][kind]}, (table, field)

for rel in relationships:
    for side in ("from", "to"):
        check(rel[side+"Table"], rel[side+"Column"], "columns")
paths = [project, pointer, model/"definition.pbism", *(report/"definition").rglob("*.json")]
for path in paths:
    doc = json.loads(path.read_text(encoding="utf-8"))
    if "$schema" not in doc:
        if path in (project, pointer, model / "definition.pbism") and doc.get("version"):
            continue  # Desktop writes these pointers without a $schema member.
        raise ValueError(f"Missing schema URI: {path}")
    if not offline:
        url = doc["$schema"]
        schema = dict(fetch(url))
        schema.setdefault("$id", url)
        for err in Draft7Validator(schema, registry=registry).iter_errors(doc):
            raise ValueError(f"{path.name} {err.json_path}: {err.message}")
    if path.name == "visual.json":
        for role in doc.get("visual", {}).get("query", {}).get("queryState", {}).values():
            for projection in role["projections"]:
                kind, expr = next(iter(projection["field"].items()))
                check(expr["Expression"]["SourceRef"]["Entity"], expr["Property"],
                      "columns" if kind == "Column" else "measures")
if offline:
    print(f"PASS: JSON parsing, three structural pointers, visual query projections and {len(relationships)} relationship endpoints. Schema validation NOT RUN.")
else:
    print(f"PASS: {len(paths)-3} schema documents, three structural pointers, visual bindings and {len(relationships)} relationships.")
