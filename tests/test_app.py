"""One local buyer workflow, from source document to approved RFP."""

from concurrent.futures import ThreadPoolExecutor
from io import BytesIO
import importlib.util
import os
from pathlib import Path
import tempfile
from threading import Event
import unittest
from unittest.mock import patch

from docx import Document


class RfpWorkflowTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        storage = cls.enterClassContext(tempfile.TemporaryDirectory())
        cls.enterClassContext(patch.dict(os.environ, {"RFP_DATA_DIR": storage, "RFP_AI_PROVIDER": ""}))
        spec = importlib.util.spec_from_file_location(
            "rfp_app_under_test", Path(__file__).resolve().parents[1] / "app.py"
        )
        cls.module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(cls.module)
        cls.client = cls.module.app.test_client()

    def test_bilingual_document_review_approval_and_export(self):
        item_name = "Classroom tables / कक्षा की मेज़"
        data = {
            "ui_language": "hi",
            "output_language": "hi",
            "organization": "नगर शिक्षा विभाग / City Education Department",
            "title": "विद्यालय फर्नीचर / School furniture",
            "contact": "Procurement office",
            "location": "Delhi",
            "deadline": "2026-12-01",
            "items": [{"name": item_name, "quantity": 1000, "unit": "tables", "specification": ""}],
        }
        created = self.client.post("/api/projects", json={"data": data})
        self.assertEqual(created.status_code, 201, created.json)
        project = created.json
        project_id = project["id"]
        data = project["data"]

        source = Document()
        source.add_paragraph("Source / स्रोत: 1,000 classroom tables / 1,000 कक्षा मेज़")
        stream = BytesIO()
        source.save(stream)
        stream.seek(0)
        uploaded = self.client.post(
            f"/api/projects/{project_id}/documents",
            data={"file": (stream, "requirements.docx")},
            content_type="multipart/form-data",
        )
        self.assertEqual(uploaded.status_code, 201, uploaded.json)
        self.assertIn("classroom tables", uploaded.json["text"])
        self.assertIn("कक्षा मेज़", uploaded.json["text"])

        unreviewed = self.client.post(f"/api/projects/{project_id}/generate")
        self.assertEqual(unreviewed.status_code, 400, unreviewed.json)

        data["reviewed_extraction"] = uploaded.json["text"]
        saved = self.client.put(f"/api/projects/{project_id}", json={"data": data})
        self.assertEqual(saved.status_code, 200, saved.json)
        self.assertEqual(self.client.post(f"/api/projects/{project_id}/generate").status_code, 400)
        data = saved.json["data"]
        data["sources_verified"] = True
        saved = self.client.put(f"/api/projects/{project_id}", json={"data": data})
        self.assertEqual(saved.status_code, 200, saved.json)
        generated = self.client.post(f"/api/projects/{project_id}/generate")
        self.assertEqual(generated.status_code, 200, generated.json)
        self.assertIn("कक्षा मेज़", generated.json["data"]["draft"])
        self.assertIn("Source / स्रोत", generated.json["data"]["draft"])

        blocked = self.client.post(f"/api/projects/{project_id}/approve")
        self.assertEqual(blocked.status_code, 400, blocked.json)
        self.assertIn("Item 1: specification is required", blocked.json["details"])
        self.assertEqual(self.client.get(f"/api/projects/{project_id}/export.docx").status_code, 409)

        data = generated.json["data"]
        data["items"][0]["specification"] = "120 cm by 60 cm tabletop"
        saved = self.client.put(f"/api/projects/{project_id}", json={"data": data})
        self.assertEqual(saved.status_code, 200, saved.json)
        regenerated = self.client.post(f"/api/projects/{project_id}/generate")
        self.assertEqual(regenerated.status_code, 200, regenerated.json)
        data = regenerated.json["data"]
        reviewer_edit = "Reviewer edit / समीक्षक संशोधन: delivery in two batches."
        data["draft"] += "\n" + reviewer_edit
        self.assertEqual(self.client.put(f"/api/projects/{project_id}", json={"data": data}).status_code, 200)
        approved = self.client.post(f"/api/projects/{project_id}/approve")
        self.assertEqual(approved.status_code, 200, approved.json)
        self.assertEqual(approved.json["status"], "approved")

        exported = self.client.get(f"/api/projects/{project_id}/export.docx")
        self.assertEqual(exported.status_code, 200)
        exported_document = Document(BytesIO(exported.data))
        text = "\n".join(p.text for p in exported_document.paragraphs)
        table_text = "\n".join(cell.text for table in exported_document.tables for row in table.rows for cell in row.cells)
        self.assertIn("120 cm by 60 cm tabletop", table_text)
        self.assertIn(reviewer_edit, text)
        self.assertIn(item_name, table_text)
        self.assertIn("कक्षा मेज़", text)

        data = approved.json["data"]
        data["reviewed_extraction"] += "\nNew reviewed source detail"
        changed = self.client.put(f"/api/projects/{project_id}", json={"data": data})
        self.assertEqual(changed.status_code, 200, changed.json)
        self.assertEqual(changed.json["status"], "draft")
        self.assertEqual(changed.json["data"]["draft"], "")
        self.assertEqual(self.client.get(f"/api/projects/{project_id}/export.docx").status_code, 409)

    def test_removing_an_item_requires_a_fresh_draft_before_approval(self):
        data = {
            "organization": "City Education Department",
            "title": "School furniture",
            "contact": "Procurement office",
            "location": "Delhi",
            "deadline": "2026-12-01",
            "items": [
                {"name": "Tables", "quantity": 10, "unit": "each", "specification": "Wood"},
                {"name": "Chairs", "quantity": 20, "unit": "each", "specification": "Steel"},
            ],
        }
        created = self.client.post("/api/projects", json={"data": data})
        self.assertEqual(created.status_code, 201, created.json)
        project_id = created.json["id"]
        generated = self.client.post(f"/api/projects/{project_id}/generate")
        self.assertEqual(generated.status_code, 200, generated.json)
        reviewed = generated.json["data"]
        reviewed["draft"] += "\nReviewed by procurement."
        saved = self.client.put(f"/api/projects/{project_id}", json={"data": reviewed})
        self.assertEqual(saved.status_code, 200, saved.json)
        self.assertIn("Reviewed by procurement.", saved.json["data"]["draft"])
        approved = self.client.post(f"/api/projects/{project_id}/approve")
        self.assertEqual(approved.status_code, 200, approved.json)

        changed = approved.json["data"]
        changed["items"].pop()
        saved = self.client.put(f"/api/projects/{project_id}", json={"data": changed})
        self.assertEqual(saved.status_code, 200, saved.json)
        self.assertEqual(saved.json["status"], "draft")
        self.assertEqual(saved.json["data"]["draft"], "")
        self.assertEqual(self.client.post(f"/api/projects/{project_id}/approve").status_code, 400)
        self.assertEqual(self.client.get(f"/api/projects/{project_id}/export.docx").status_code, 409)

    def test_late_model_response_preserves_a_newer_edit_or_approval(self):
        data = {"organization": "Library", "title": "Shelving", "contact": "Buyer",
                "location": "Delhi", "deadline": "2027-01-31", "items": [
                    {"name": "Shelf", "quantity": 4, "unit": "each", "specification": "Steel"}]}
        for action in ("edit", "approve"):
            with self.subTest(action=action):
                project = self.client.post("/api/projects", json={"data": data}).get_json()
                path = f"/api/projects/{project['id']}"
                ready = self.client.post(path + "/generate").get_json()
                started, resume = Event(), Event()

                def paused_model(_data):
                    started.set()
                    if not resume.wait(timeout=10):
                        raise TimeoutError("Reviewer never released model stub")
                    return "Late completion.", "stub", ""

                with patch.object(self.module, "ai_narrative", paused_model), ThreadPoolExecutor(1) as worker:
                    pending = worker.submit(self.module.app.test_client().post, path + "/generate")
                    try:
                        self.assertTrue(started.wait(timeout=10))
                        if action == "edit":
                            ready["data"]["items"][0]["quantity"] = 7
                            result = self.client.put(path, json={"data": ready["data"]})
                        else:
                            result = self.client.post(path + "/approve")
                        self.assertEqual(result.status_code, 200)
                    finally:
                        resume.set()
                    self.assertEqual(pending.result(timeout=10).status_code, 409)
                self.assertEqual(self.client.get(path).get_json(), result.get_json())
                if action == "approve":
                    self.assertEqual(self.client.get(path + "/export.docx").status_code, 200)

    def test_change_during_approval_keeps_new_revision_unapproved(self):
        data = {"organization": "Library", "title": "Shelving", "contact": "Buyer",
                "location": "Delhi", "deadline": "2027-01-31", "items": [
                    {"name": "Shelf", "quantity": 4, "unit": "each", "specification": "Steel"}]}
        project = self.client.post("/api/projects", json={"data": data}).get_json()
        path = f"/api/projects/{project['id']}"
        draft = self.client.post(path + "/generate").get_json()["data"]
        checked, resume = Event(), Event()
        validate = self.module.approval_errors

        def paused_validation(data):
            errors = validate(data)
            checked.set()
            if not resume.wait(timeout=10):
                raise TimeoutError("Reviewer never released approval validation")
            return errors

        with patch.object(self.module, "approval_errors", paused_validation), ThreadPoolExecutor(1) as worker:
            pending = worker.submit(self.module.app.test_client().post, path + "/approve")
            try:
                self.assertTrue(checked.wait(timeout=10))
                draft["items"][0]["quantity"] = 8
                edit = self.client.put(path, json={"data": draft})
                self.assertEqual(edit.status_code, 200)
            finally:
                resume.set()
            self.assertEqual(pending.result(timeout=10).status_code, 409)
        self.assertEqual(self.client.get(path).get_json(), edit.get_json())
        self.assertEqual(self.client.get(path + "/export.docx").status_code, 409)


if __name__ == "__main__":
    unittest.main()
