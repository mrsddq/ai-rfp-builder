"""Run from the repository root with python -m evals.draft_gate."""

from io import BytesIO
import json
import os
from pathlib import Path
import tempfile
from unittest.mock import patch

from docx import Document


def check(condition, message):
    if not condition:
        raise AssertionError(message)


def evaluate(case, client):
    language = case["language"]
    rows = case["rows"]
    keys = ("name", "quantity", "unit", "specification")
    fields = {
        "organization": "Example school",
        "title": "कक्षा सामग्री" if language == "hi" else "Classroom supplies",
        "contact": "Procurement office",
        "location": "Example campus",
        "deadline": "2030-04-17",
        "output_language": language,
        "items": [dict(zip(keys, row, strict=True)) for row in rows],
    }
    created = client.post("/api/projects", json={"data": fields})
    check(created.status_code == 201, f"create returned {created.status_code}")
    url = "/api/projects/" + created.json["id"]

    provider = case["provider"]
    reply = case.get("reply", "")
    response = BytesIO(json.dumps({"response": reply}).encode())
    env = {"RFP_AI_PROVIDER": "" if provider == "disabled" else "ollama", "OLLAMA_MODEL": "fixture"}
    error = TimeoutError("synthetic timeout") if provider == "timeout" else None
    with patch.dict(os.environ, env), patch("app.urlopen", return_value=response, side_effect=error) as stub:
        generated = client.post(url + "/generate")
        check(stub.call_count == int(provider != "disabled"), "unexpected provider call count")
    check(generated.status_code == 200, f"generation returned {generated.status_code}")
    result = generated.json
    draft = result["data"]["draft"]
    check(result["generation_mode"] == case["expected_mode"], "wrong generation mode")
    fallback = case["expected_mode"] == "template" and provider != "disabled"
    check(bool(result["generation_warning"]) == fallback, "wrong fallback disclosure")
    if reply:
        check((reply in draft) == (case["expected_mode"] == "ai"), "provider text retention mismatch")
    required = "[जानकारी जोड़ें]" if language == "hi" else "[To be completed]"
    expected_lines = [
        " | ".join([str(number), *(value or required for value in row)])
        for number, row in enumerate(rows, 1)
    ]
    actual_lines = [line for line in draft.splitlines() if line.partition(" | ")[0].isdigit()]
    check(actual_lines == expected_lines, "generated BOQ differs from the buyer's rows")
    approval = client.post(url + "/approve")
    exported = client.get(url + "/export.docx")
    if "approval_error" in case:
        check(approval.status_code == 400 and case["approval_error"] in approval.json["details"],
              "incomplete item passed approval or failed for another reason")
        check(exported.status_code == 409, "export permitted for an incomplete item")
        return

    check(approval.status_code == 200 and exported.status_code == 200, "approval or export failed")
    table, = Document(BytesIO(exported.data)).tables
    actual_rows = [[cell.text for cell in row.cells] for row in table.rows[1:]]
    check(actual_rows == [[str(i), *row] for i, row in enumerate(rows, 1)], "DOCX BOQ mismatch")
    changed = approval.json["data"]
    changed["items"][0]["quantity"] = "17"
    saved = client.put(url, json={"data": changed})
    check(saved.status_code == 200 and saved.json["status"] == "draft", "edit did not reopen review")
    check(client.get(url + "/export.docx").status_code == 409, "export allowed after quantity edit")


def main():
    cases = json.loads(Path(__file__).with_name("draft_cases.json").read_text(encoding="utf-8"))
    check(cases and len({case["id"] for case in cases}) == len(cases), "fixtures empty or duplicated")
    results = []
    with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, {"RFP_DATA_DIR": tmp}):
        from app import app  # The application initializes its local database on import.

        client = app.test_client()
        for case in cases:
            try:
                evaluate(case, client)
            except Exception as exc:
                results.append({"id": case["id"], "language": case["language"], "passed": False,
                                "error": f"{type(exc).__name__}: {exc}"})
            else:
                results.append({"id": case["id"], "language": case["language"], "passed": True})
    passed = sum(result["passed"] for result in results)
    print(json.dumps({"suite": "offline-draft-v1", "passed": passed, "total": len(cases), "cases": results},
                     indent=2))
    return int(passed != len(cases))


if __name__ == "__main__":
    raise SystemExit(main())
