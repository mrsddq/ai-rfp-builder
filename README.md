# AI RFP Builder

A local-first, English/Hindi buyer-side RFP drafting app. It turns item requirements and reviewed source documents into an editable procurement draft, then exports the approved version as DOCX or a browser-printable PDF.

## Repository map

| Path | Purpose and status |
| --- | --- |
| Root Flask app | Runnable local prototype with reviewed requirements, approval checks, and export. |
| [platform/apps/web](platform/apps/web) | Recovered React eight-stage UI; contains demonstration content. |
| [platform/services/api](platform/services/api) | Recovered FastAPI/PostgreSQL service; AI suggestions are mocked. |
| [platform/infra](platform/infra) | Partial Terraform, Kubernetes, Helm, Jenkins and operations source; reference only. |
| [Platform source and gaps](platform/README.md) | Recovery provenance, component maturity, and validation boundaries. |
| [Senior engineering guide](docs/interview/DevOps_MLOps_End_to_End_Interview_Guide.md) | 36 conceptual answers, 12 STAR scenarios, four senior design answers, SWOT, SMART, and labs. |
| [Architecture and decisions](docs/ARCHITECTURE.md) | Intended data flow, release contract, tradeoffs, and environment ownership. |
| [Operations and recovery](docs/OPERATIONS.md) | Promotion gates, observability, incident diagnosis, and restore acceptance. |

The root prototype and recovered platform snapshot are separate implementations. The supplied archive is truncated; this repository does not contain the complete consolidated platform or demonstrate a production deployment. Start with the root app for a working local workflow.

## Workflow

For the proposed eight-stage AI product architecture, recalled tool roles, and Local → Dev1 → Dev → UAT → Production handoff, see [Product workflow / उत्पाद कार्यप्रवाह](docs/WORKFLOW.md). That document separates the intended system from what this local MVP implements.

1. Enter organization and tender details.
2. Add items, quantities, units, and specifications (BOQ).
3. Upload DOCX, PDF, PNG, or JPEG reference files.
4. Check and edit extracted text before using it.
5. Generate a draft. A deterministic template works without an AI service.
6. Edit the draft and resolve missing-field warnings.
7. Approve and export the reviewed version.

Original uploads stay local. The app does not publish a tender or submit a bid. A human reviewer remains responsible for specifications, procurement rules, and final approval.

## Run locally

```powershell
py -3 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe app.py
```

Open <http://127.0.0.1:5000>. Project data is stored in `data/`, which Git ignores. Keep this local server on a trusted machine; it has no user login yet.

### Scanned files and Hindi OCR

The Python install can parse digital DOCX and text PDFs directly. Scanned PDFs and images need the Tesseract executable on `PATH`, with `eng` and `hin` language data. The Docker image includes both:

```powershell
docker build -t ai-rfp-builder .
docker volume create ai-rfp-data
docker run --rm -p 127.0.0.1:5000:5000 -v ai-rfp-data:/app/data ai-rfp-builder
```

OCR results must be reviewed before they influence a draft, especially quantities and Hindi tables.

## Optional AI drafting

The core RFP and BOQ work without an AI connection. Set a supported provider and its exact model ID to add AI-written narrative; the item quantities and specifications remain controlled by the saved project data. API keys belong in environment variables, never in uploaded documents or Git.

Choose one provider with `RFP_AI_PROVIDER`:

| Provider | Environment variables |
| --- | --- |
| Ollama | `RFP_AI_PROVIDER=ollama`, `OLLAMA_MODEL=<installed model>`; optionally `OLLAMA_URL` (full `/api/generate` endpoint) |
| Gemini | `RFP_AI_PROVIDER=gemini`, `GEMINI_MODEL=<available model ID>`, `GEMINI_API_KEY=<key>` |
| Bedrock | `RFP_AI_PROVIDER=bedrock`, `BEDROCK_MODEL_ID=<in-region model ID>`, normal AWS credentials and region configuration |

If a provider is unavailable, the app labels its output as a template draft. Only a short narrative section uses the model; BOQ quantities and specifications come from reviewed project fields.

## Check

```powershell
.\.venv\Scripts\python.exe -m unittest discover -s tests -v
```

The tests cover bilingual requirements, missing specifications, stale-draft approval, and the reviewed DOCX export.
GitHub Actions runs the tests and builds the Docker image on pushes and pull requests.

## Scope

This first release supports buyer-side RFP drafts and local document storage. Before hosting it for multiple organizations, add authenticated accounts, tenant isolation, organization-specific policy rules, backed-up storage, and a tested India-region deployment. Qdrant, OpenSearch, supplier bid responses, and model training are later decisions that should be driven by real retrieval and workflow needs.
