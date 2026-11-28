# Validation record

## Public release checks

Run `python -m evals.draft_gate` to replay the six synthetic English and Hindi cases against a temporary database. The JSON report identifies the failing case and returns a nonzero exit status on a regression. GitHub Actions includes the per-case results in the workflow summary.

The root workflow tests also exercise two overlapping requests through independent HTTP test clients. A delayed model response must yield HTTP 409 after a newer save or approval. If an edit arrives during approval, the edited record must survive and its export must remain blocked until the buyer reviews it again. These checks exercise persisted revisions. Model response quality and multi-user editing require separate evaluation.

## Source import checks

Prepared 13 November 2026 for the recovered source import. This records specific checks, not production readiness.

| Check | Evidence and boundary |
| --- | --- |
| Local Flask workflow | Two unittest cases passed: bilingual extraction/review/approval/export and stale-draft invalidation after item removal. |
| Docker runtime | Corrected image built successfully; Tesseract executable listed English and Hindi data; the Flask homepage returned HTTP 200 inside the image. |
| React UI | Vite production build passed; three Vitest checks passed for the dashboard route, required-field blocking and preventing a jump to Finalize. |
| Frontend dependencies | Lockfile regenerated after correcting an unavailable test package, React peer conflict and incompatible test-runner generation. Production dependency audit reported zero known vulnerabilities at check time. |
| FastAPI source | All 62 recovered Python files parsed successfully. No database, object-store, queue or missing-service integration test was run. |
| Source provenance | 692 published source entries came from complete ZIP entries with CRC/length verification; hashes and sanitization transforms are in `platform/source-manifest.json`. Import hashes precede subsequent tracked fixes. |
| Secret scan | Gitleaks 8.30.1 scanned a separate publication-file snapshot with zero findings after replacing one embedded credential example. Tool download was verified against the official release checksum. This does not guarantee absence of every possible secret. |
| Interview artifact | 34 Word pages rendered and visually inspected; 36 conceptual, 12 scenario and four senior design answers. Three project stories are grounded in the supplied handover; hypothetical outcomes are labelled. |

GitHub Actions separately runs the Flask tests and image build/OCR check, the frontend build/tests, and API syntax/secret checks. A green run covers those jobs only.

Known limits: the frontend includes demo content and large assets; the API suggestions remain mocked; extraction/retrieval/ingestion implementations and parts of Terraform are missing. No live AWS/EKS query, GPU benchmark, client deployment, model evaluation or restore drill was performed. The root app remains a local prototype without multi-user authentication.
