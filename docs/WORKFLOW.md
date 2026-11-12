# AI RFP Builder: product workflow / उत्पाद कार्यप्रवाह

This is the original **working design** based on the product description shared on 20 October 2026. The repository now also includes a [partial platform source snapshot](../platform/README.md) recovered from the later supplied archive. See the updated [architecture](ARCHITECTURE.md) for the eight-screen platform design and [operations](OPERATIONS.md) for its validation gaps. This document preserves the original processing workflow; it is not evidence of a deployed Government of India system.

**Hindi summary:** संस्था अपनी ज़रूरतें और पुराने दस्तावेज़ देती है → सिस्टम text/OCR निकालता है → व्यक्ति निकाली गई जानकारी जाँचता है → approved references से जानकारी खोजी जाती है → AI स्रोत के आधार पर RFP draft बनाता है → व्यक्ति संपादन और अनुमोदन करता है → final दस्तावेज़ तथा audit record बनते हैं। सात user screens के पीछे नीचे के आठ processing stages चल सकते हैं; ये आठ stages अभी प्रस्तावित हैं, पुष्टि किया हुआ UI contract नहीं।

## Eight processing stages / आठ चरण

| Stage | Work and output | Gate before moving on |
| --- | --- | --- |
| 1. Intake / आवश्यकता | Capture buyer, RFP title, contact, location, deadline, language, items, quantities, units, specifications, and any organization template. Save a structured requirement record. | Required fields and quantity/unit formats validate. Never invent missing procurement rules. |
| 2. Upload / दस्तावेज़ | Accept authorized reference DOCX, PDF, and scans. Keep the original, checksum, source owner, upload time, and access scope. | Check file type, size, malware policy, permissions, and duplicate/version handling. |
| 3. Extract / डेटा निकालना | Parse digital text and tables; run OCR for scanned pages; retain page/section references and extraction warnings. | Low-confidence text, tables, and figures are flagged, not silently treated as facts. |
| 4. Verify / सत्यापन | A reviewer compares extracted text with the original and corrects item names, quantities, units, specifications, and reference clauses. Save a reviewed version. | Unverified source content cannot drive generation. Changes invalidate downstream drafts. |
| 5. Retrieve / प्रासंगिक स्रोत | Chunk and index **approved** templates and references, then retrieve relevant passages for this RFP with source IDs. OpenSearch is one proposed keyword/semantic retrieval backend. | Enforce organization and document permissions; show the passages actually retrieved. |
| 6. Generate / AI draft | A versioned prompt sends structured requirements and allowed passages through an approved model gateway. Generate purpose, scope, delivery, response instructions, and draft criteria. Keep BOQ quantities/specifications bound to reviewed fields; attach citations to source-derived claims. | Reject unsupported facts and conflicting quantities; record model, prompt, retrieval, and source versions. Model training is not required for each RFP. |
| 7. Review and approve / संपादन व अनुमोदन | Show an editable draft, source links, missing-field warnings, and a comparison to source requirements. An authorized reviewer edits and signs off a specific revision. | Any later change to requirements, sources, or draft withdraws that approval. No auto-approval by the model. |
| 8. Export and audit / अंतिम दस्तावेज़ | Export the approved revision to DOCX/PDF and retain who approved what, when, and which sources/model version were used. Publication or tender submission is a separate authorized action. | Export the immutable approved revision; apply retention and access rules. |

```mermaid
flowchart LR
  UI[Buyer UI] --> API[Workflow API]
  API --> RAW[Original files]
  RAW --> EXT[Extraction and OCR]
  EXT --> REVIEW[Human source review]
  REVIEW --> STORE[Reviewed requirements and source record]
  STORE --> INDEX[Approved retrieval index]
  STORE --> GEN[Model gateway]
  INDEX --> GEN
  GEN --> DRAFT[Versioned RFP draft]
  DRAFT --> APPROVE[Human edit and approval]
  APPROVE --> EXPORT[DOCX/PDF and audit record]
```

The relational workflow store and original files are the records of truth. The search index can be rebuilt from approved sources. Analytics and traces are derived records, not substitutes for the approved RFP or its evidence.

## Where the recalled tools fit / टूल्स की भूमिका

These are **candidate roles**, not a claim that the client has installed each service:

| Tool | Possible responsibility in this product |
| --- | --- |
| Ollama, Gemini, or Amazon Bedrock | Model serving/generation behind an approved gateway; exact model and data-handling choice must be set per environment. |
| OpenSearch | Search approved references, including hybrid keyword and semantic retrieval; return source IDs with passages. [Docs](https://docs.opensearch.org/latest/vector-search/ai-search/hybrid-search/index/) |
| Langflow | Build and run visual AI flows. It also emits service-health telemetry and supports LLM tracing integrations. [Docs](https://docs.langflow.org/) · [Observability](https://docs.langflow.org/observability-opentelemetry) |
| Langfuse, **if this is the remembered monitoring tool** | Prompt/model/retrieval tracing and evaluations. It integrates with Langflow; self-hosting uses ClickHouse for trace data. Confirm the name against the actual repo or Slack workflow. [Integration](https://langfuse.com/integrations/no-code/langflow) · [Self-hosting](https://langfuse.com/self-hosting) |
| ClickHouse | Analytical/event or trace queries if that is how the real system is configured. Do not assume it stores editable RFPs. [Langfuse architecture](https://langfuse.com/self-hosting) |
| Kubeflow | Reproducible ingestion, evaluation, and optional training pipelines on Kubernetes. A retrieval-based first version need not fine-tune a model. [Pipelines](https://www.kubeflow.org/docs/components/pipelines/concepts/pipeline/) |
| Kubernetes | Run application and worker containers with health checks, scaling, and rollout controls. [Docs](https://kubernetes.io/docs/concepts/index.html) |
| Terraform | Define account-specific infrastructure and review infrastructure changes as code. [Docs](https://developer.hashicorp.com/terraform/intro) |
| CloudWatch | AWS operational logs, metrics, and alarms. [Docs](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/GettingStarted.html) |
| “Qflow” | **Unresolved:** several products use this name. Do not assign it a role until the exact repository, package, or architecture diagram is available. |

Observability should answer two different questions: CloudWatch/OpenTelemetry for service health, latency, errors, and Kubernetes; a prompt tracing system, if approved, for model inputs/outputs, retrieved sources, quality, and cost. Review what sensitive content may be retained in traces before enabling prompt capture.

## Environments and responsibility / खाते और ज़िम्मेदारी

The user described **four AWS accounts plus a local workstation**. The table records that description; it does not verify that the accounts or deployments exist.

| Stage | Purpose | Responsibility described |
| --- | --- | --- |
| Local | Develop and run focused tests with synthetic/redacted samples. | Developer |
| Dev1 AWS account | Internal integration and experiments: extraction, retrieval, generation, evaluation, and container deployment. | Developer's current scope |
| Dev AWS account | Client-side development/testing in the client's environment. | Manager/other authorized team member |
| UAT AWS account | Business users test representative RFPs and sign off acceptance criteria. | Client/authorized UAT team |
| Production AWS account | Approved live workload with operational support and release controls. | Authorized production owners |

Recommended handoff: run automated tests and a fixed evaluation set in Dev1, publish an immutable container image and infrastructure change for review, then let each account owner approve promotion and apply its own configuration/secrets. Keep test and production data, credentials, audit records, and permissions separated. AWS recommends account separation for isolation. [AWS account guidance](https://docs.aws.amazon.com/wellarchitected/latest/security-pillar/aws-account-management-and-separation.html)

## What is implemented here / इस repo में अभी क्या है

The local MVP already provides the seven screens, DOCX/PDF/image intake, extraction with optional OCR, human source verification, a structured BOQ, editable draft, approval gate, and DOCX/browser-print export. Optional Ollama/Gemini/Bedrock writes **only a short purpose paragraph**; the rest is a deterministic template. It has no user login, tenant isolation, retrieval index, source-linked AI sections, Langflow/Langfuse, Kubeflow, ClickHouse, Terraform, Kubernetes, or four-account deployment. The existing CI tests the local workflow and builds its Docker image.

Before calling a later version production-ready, verify the actual client architecture and ownership; implement authentication/roles and tenant isolation, source-level citations, policy-reviewed templates, prompt-injection handling, approval/audit controls, backup and recovery, deployment rollback, and an evaluation set covering quantities, Hindi/English extraction, missing clauses, and unsupported model claims. Agree on the allowed AWS Region, external model data flow, retention, and procurement/legal review with the organization's authorized owners.

The next integration input is the actual Dev1 repository or the original architecture/workflow message. That will resolve “Qflow,” Langflow versus Langfuse, exact model IDs, chosen retrieval store, account boundaries, and deployment ownership without guessing.
