# AI RFP Builder architecture and engineering decisions

This is the intended platform design, grounded in the supplied source and dated Dev1 handover. The root prototype implements a smaller local workflow. The recovered split services contain mocks and missing components; architecture statements below are design requirements unless explicitly described as implemented.

## Product journey

1. **Brief:** enter buyer, procurement purpose, quantities, units, specifications and budget information.
2. **Document and template:** upload references and choose the approved document instrument.
3. **Knowledge base:** select authorized rulebooks, templates and corpus revisions.
4. **Requirements:** review extracted text, tables, OCR uncertainty and structured facts.
5. **References:** retrieve applicable passages and retain document, page and version identifiers.
6. **Draft:** generate grounded sections while preserving reviewed quantities and specifications.
7. **Compliance:** check missing fields, conflicts and unsupported clauses; permit human editing.
8. **Finalize:** approve a particular revision, export its snapshot and retain the audit record.

Example: 1,000 tables, 200 chairs and 500 CPUs are procurement quantities. They do not establish server count, user count or platform throughput.

```mermaid
flowchart TD
    Buyer[Buyer and reviewer UI] --> API[Workflow API and revision checks]
    API --> DB[(PostgreSQL workflow and audit)]
    API --> Objects[(Originals and approved exports)]
    Objects --> Extract[Extraction worker and approved OCR]
    Extract --> Review[Human fact and table review]
    Corpus[Approved versioned corpus] --> Ingest[Normalize chunk embed and index]
    Ingest --> Lexical[(OpenSearch lexical index)]
    Ingest --> Vector[(Qdrant vector index)]
    Review --> Retrieve[Authorized hybrid retrieval and reranking]
    Lexical --> Retrieve
    Vector --> Retrieve
    Retrieve --> Model[Self hosted model serving]
    Model --> Validate[Schema quantity citation and revision checks]
    Validate --> Edit[Human edit and compliance review]
    Edit --> Approve[Approve immutable revision and export]
    Approve --> DB
    Approve --> Objects
```

## Integrity and isolation

Store originals and structured extraction with provenance; flattening everything into text loses table and page relationships. A generation record must identify its input revision, selected sources, corpus/index version, model/prompt version and output. Retrieval must apply tenant and document authorization before supplying context. Citation existence alone does not prove that a claim is supported.

Approval and export must refer to the same revision. Requirement, source or draft changes invalidate affected approval state. Use optimistic concurrency or an equivalent transactional check to prevent concurrent edits from approving stale data. The root prototype has stale-draft regression coverage; the imported services require their own full workflow verification.

## Decisions and alternatives

| Decision | Reason | Revisit when |
| --- | --- | --- |
| RAG before fine-tuning | Procurement clauses change; retrieval provides explicit source/version links. | Evaluated failures persist after extraction, retrieval and prompt improvements, with authorized training data. |
| Structured BOQ remains authoritative | A language model must not silently alter quantities, units or specifications. | Never remove this integrity boundary; improve validation and reviewer UX. |
| Separate offline ingestion and online drafting | Batch indexing should not consume interactive latency budgets. | Small deployments may use one process, provided queueing and isolation remain adequate. |
| OpenSearch plus Qdrant reflects supplied design | Lexical and vector retrieval can be independently tuned. | Benchmark a single-store alternative; retain two systems only for measured benefit. |
| Self-hosted inference for the intended client platform | Supplied handover specifies India residency and no external AI APIs. | Only an approved architecture/policy change can alter the data path. Root MVP provider options are separate. |
| Langfuse for LLM traces | Trace retrieval/model steps, latency, versions and evaluation links. | Choose another implementation if it meets privacy and operational requirements. Langflow is workflow composition, not the same product. |
| Kubeflow, MLflow, Valkey and ClickHouse are conditional | Pipelines, registry, cache and analytics have different responsibilities. | Add each only when an owned lifecycle or measured workload needs it. Their full production deployment is not evidenced here. |

## Environments and delivery

Desired promotion: local development → Dev1 internal integration → client Dev → UAT → production. These are environment roles, not proof of five AWS accounts. The handover and recovered configuration contain inconsistent names; exact account, cluster and state mapping must be reconciled before provisioning. Laraib's documented scope is Dev1 delivery and integration; client environment promotion is a separate ownership boundary.

The supplied design uses `ap-south-1` as primary and `ap-south-2` for DR. Apply residency controls to OCR, telemetry, backups and support exports as well as inference. Do not claim an RTO/RPO or regulatory certification from region selection alone.

Promote a compatible bundle: application and serving image digests, model/tokenizer, prompt, extraction schema, embedding model, index build, retrieval configuration, evaluation report and policy version. Terraform state, model artifacts and application data require separate access and recovery controls.

## Capacity reasoning

Use measured document/page distributions and token workloads. An illustrative 10,000 documents/day is 0.116 documents/second on average. At ten times peak and 60 CPU-seconds per document, about 69.4 CPU cores are busy; targeting 70% utilization gives roughly 100 cores before skew, retries and other services. These are assumptions, not project statistics.

At 3 drafting requests/second and 20 seconds average time in the measured system, Little's Law gives about 60 concurrent requests in steady state. GPU count still requires a representative benchmark of tokens, batching, KV cache, VRAM, queueing, quality and runtime compatibility. Admission limits and durable job status protect the user journey under overload.

Primary technical reading: [Kubernetes GPU scheduling](https://kubernetes.io/docs/tasks/manage-gpus/scheduling-gpus/), [vLLM metrics](https://docs.vllm.ai/en/stable/usage/metrics/), [OpenSearch hybrid search](https://docs.opensearch.org/latest/vector-search/ai-search/hybrid-search/index/), [Langfuse observability](https://langfuse.com/docs/observability/overview), [Kubeflow pipelines](https://www.kubeflow.org/docs/components/pipelines/concepts/pipeline/).
