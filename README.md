# AI RFP Builder

[![CI](https://github.com/mrsddq/ai-rfp-builder/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/mrsddq/ai-rfp-builder/actions/workflows/ci.yml)

Create an English or Hindi request for proposal from a buyer's item list and reviewed reference documents. The local app keeps the bill of quantities in structured fields, lets a model draft the purpose paragraph, and exports a Word document after the buyer approves a revision. The complete workflow also runs offline with a template.

**उदाहरण** — 1,000 मेज़ और 200 कुर्सियों की ज़रूरत दर्ज करें, पुराने दस्तावेज़ से निकली शर्तें जाँचें और मसौदा संपादित करें। अनुमोदन के बाद उसी संस्करण की Word फ़ाइल डाउनलोड करें।

## Run the application

```sh
git clone https://github.com/mrsddq/ai-rfp-builder.git
cd ai-rfp-builder
docker build -t ai-rfp-builder .
docker run --rm -p 127.0.0.1:5000:5000 -v ai-rfp-data:/app/data ai-rfp-builder
```

Open <http://127.0.0.1:5000>. The volume holds the SQLite database and original uploads across restarts. The app serves one trusted local workspace. Everyone with access to its HTTP endpoint can read or edit projects. Keep the loopback binding when running it on a shared network.

For development with Python 3.13, create a virtual environment, install `requirements.txt`, and run `python app.py`. Digital PDFs and DOCX files work with the Python dependencies. For scanned PDFs or images, install the Tesseract executable and its `eng` and `hin` language data, or use the Docker image above.

## Follow one request

A buyer requests 1,000 tables. A scanned reference mentions both tables and chairs. The buyer reviews the extracted passage and records the actual line items, units and specifications. Generation takes the quantities from those fields. The reviewer can then edit the draft, approve it and download the approved snapshot as DOCX or use the browser print view to save a PDF.

```mermaid
flowchart LR
    Items[Buyer and line items] --> Draft[Compose draft]
    Upload[PDF, DOCX or scan] --> Extract[Extract text or run OCR]
    Extract --> Review[Buyer verifies excerpts]
    Review --> Draft
    Purpose[Optional AI purpose paragraph] --> Draft
    Draft --> Edit[Human edit]
    Edit --> Approve[Approve revision]
    Approve --> Export[Export snapshot]
```

**Draft integrity.** A change to an item or reviewed source clears the old draft. Missing specifications block approval. A generation call that finishes after a saved edit or an intervening approval returns HTTP 409. Approval also checks that the content version still matches the one it validated. Reload the project after a conflict and review the saved version.

**Model input.** With a provider enabled, the app sends the title, organization, item names and up to 1,200 characters of reviewed source text to the configured endpoint. Original file bytes stay in local storage. Provider failures, empty or overlong responses, and responses containing digits trigger a labelled template fallback. These checks catch some invalid output. A reviewer still needs to assess factual support in fluent text.

| Drafting mode | Configuration |
| --- | --- |
| Offline template | Leave `RFP_AI_PROVIDER` unset. |
| Ollama | Set `RFP_AI_PROVIDER=ollama` and `OLLAMA_MODEL` to an installed model. `OLLAMA_URL` accepts a full generation endpoint reachable from the app process. |
| Gemini | Set `RFP_AI_PROVIDER=gemini`, `GEMINI_MODEL` and `GEMINI_API_KEY`. |
| Amazon Bedrock | Set `RFP_AI_PROVIDER=bedrock`, `BEDROCK_MODEL_ID`, AWS region and runtime credentials. |

## Reproduce the release checks

From the repository root with the Python dependencies installed, run

```sh
python -m unittest discover -s tests -v
python -m evals.draft_gate
```

The evaluation produces JSON and exits with a failure if any case fails. Its six synthetic briefs cover English and Hindi, multi-line orders, conflicting model quantities, an inference timeout and a missing specification. The checks compare draft and exported DOCX rows against the fixture and verify when export must be blocked. Simulated provider replies make failures reproducible without credentials. Live model factuality, OCR accuracy and GPU performance require separate measurements. [Evaluation cases](evals/draft_cases.json) · [CI results](https://github.com/mrsddq/ai-rfp-builder/actions/workflows/ci.yml)

## Explore the engineering work

| Component | What you can verify |
| --- | --- |
| [Local backend](app.py) and [workflow tests](tests/test_app.py) | Source review, generation, revision consistency, approval and document export. |
| [React frontend](platform/apps/web) | An eight-stage procurement UI with an independent build and navigation tests. Some screens use demo data. |
| [FastAPI service](platform/services/api) | API routes, data models, migrations and storage integrations. Its AI suggestion client returns a fixture. CI checks Python syntax. |
| [Infrastructure](platform/infra) | Recovered Terraform, Helm, Kubernetes and Jenkins configuration. Several service implementations and provisioning roots are missing. |
| [Architecture](docs/ARCHITECTURE.md) and [operations](docs/OPERATIONS.md) | The intended platform design, release criteria, observability and recovery decisions. |

The root Flask app is the runnable implementation. The React, FastAPI and infrastructure directories belong to an earlier multi-service platform. Their provenance, status and missing components are recorded in the [source inventory](platform/README.md). The repository also includes the [bilingual workflow](docs/WORKFLOW.md), [validation record](docs/VALIDATION.md) and [DevOps/MLOps interview guide](docs/interview/DevOps_MLOps_End_to_End_Interview_Guide.md).
