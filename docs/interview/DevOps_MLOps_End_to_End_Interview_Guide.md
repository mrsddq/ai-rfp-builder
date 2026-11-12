# Senior DevOps and MLOps Interview Preparation

Laraib Ahmad Siddiqui   |   Concepts scenarios STAR SWOT and SMART   |   13 November 2026

This guide prepares you for senior engineering interviews: explain infrastructure decisions, diagnose failures, and discuss ML systems from ingestion to operations. FAANG is a standard of engineering rigor here, not a claim of employment at those companies.

Learn the reasoning behind each answer. Explain what a component does, how it fails, what evidence separates possible causes, and how you verify recovery. A strong answer is specific about your own contribution and explicit about the scope of any example.

Project stories S01 to S03 use the supplied RFP handover and your confirmation that Nadim-listed contributions belong to Laraib Ahmad Siddiqui. They concern Dev1. S04 to S12 are hypothetical practice cases; their expected results and lab targets are not claims about your employment history.

The source archive is partial and includes older mocked application components. Use the RFP architecture as a reference design, and describe the dated handover claims as historical. Current production status, complete cluster ownership, and a live GPU topology were not established by that material.

## Guide map

| Topic | Questions | What to demonstrate |
| --- | --- | --- |
| Foundations and system reasoning | C01 to C04 | Explain the whole service and isolate a bottleneck. |
| Containers and Kubernetes | C05 to C12 | Connect application behavior to scheduling, networking, and capacity. |
| Terraform delivery and security | C13 to C18 | Show ownership, reproducibility, and controlled access. |
| Reliability and ML lifecycle | C19 to C24 | Separate operational health from model and data quality. |
| Retrieval serving and performance | C25 to C32 | Reason about quality, GPU memory, releases, privacy, and cost. |
| Ingestion consistency and isolation | C33 to C36 | Handle retries, index upgrades, concurrent edits, and security boundaries. |
| STAR practice | S01 to S12 | Tell three supported project stories and work through nine hypothetical incidents. |
| SWOT SMART labs and mock interview | Closing practice | Turn evidence gaps into measurable preparation. |

Use 60 to 90 seconds for a conceptual answer and about two minutes for a project story. For a scenario, state the current impact, the next discriminating check, and the condition that would make you change your hypothesis.

## Reference system from brief to approved document

| User step | Behind the screen |
| --- | --- |
| Brief | Validate structured buyer input and uploads; preserve originals and provenance. |
| Document and Template | Choose an approved instrument/template and required fields. |
| Knowledge Base | Select authorized, applicable rulebooks and a corpus release. |
| Requirements | Review extracted facts, quantities, units, and unresolved details. |
| References | Retrieve relevant passages with permissions, versions, and source identifiers. |
| Draft | Generate grounded sections while retaining structured BOQ values. |
| Compliance | Check coverage, conflicting facts, and unsupported provisions; human review remains required. |
| Finalize | Approve a specific revision and export it with its audit and source record. |

Picture a buyer requesting 1,000 tables and 200 chairs. Those are business quantities, not infrastructure scale. The browser saves a structured requirement record. An upload service stores originals; a worker extracts text and tables, invokes approved OCR when needed, and presents uncertain facts for review.

An approved corpus is ingested separately: normalize documents, retain page references, split meaningful passages, generate versioned embeddings, and build the lexical and vector indexes. A request retrieves only applicable and authorized passages, optionally reranks them, and sends the selected context plus reviewed requirements to the serving endpoint.

The model produces a draft, not an approval. The backend validates required structure, quantities, citations, and revision dependencies. A human reviews the text and approves a snapshot. Export must use that snapshot; a later source or requirement change must invalidate the relevant approval.

Describe the delivery plane separately: Terraform creates approved cloud resources; Kubernetes runs services; CI/CD publishes an immutable image and reviewed configuration; the model/corpus evaluation gate decides whether an AI release is safe to promote. Operational monitoring and LLM traces share a request identifier, with sensitive content filtered according to policy.

```mermaid
flowchart LR
  UI[Buyer brief and documents] --> API[Workflow API]
  API --> EX[Extraction and source review]
  EX --> RET[Authorized retrieval]
  KB[Approved corpus and indexes] --> RET
  RET --> LLM[Self hosted inference]
  LLM --> VAL[Draft and citation validation]
  VAL --> HUMAN[Human editing and approval]
  HUMAN --> OUT[Approved export and audit]
```

## How to use STAR SWOT and SMART

| Framework | Use | How to apply it |
| --- | --- | --- |
| Concept explanation | Definitions and design questions | Explain the mechanism, why it matters, a concrete example, and a tradeoff. STAR is optional here. |
| STAR | Experience and incident questions | Situation, Task, Action, Result. Separate your action from team work. Results must be supported or explicitly expected in a hypothetical case. |
| SWOT | Preparation and positioning | Strengths, Weaknesses, Opportunities, Threats. Use it to identify what you can demonstrate and which technical gaps need evidence. |
| SMART | Practice and improvement goals | Specific, Measurable, Achievable, Relevant, Time-bound. Use concrete lab deliverables and review dates instead of vague promises. |

Keep the Situation brief. State your Task and scope in one sentence. Spend most of the answer on Action: the evidence, reasoning, change, and safe decision. Finish with the Result and what was learned. A missing metric is not a reason to invent one; a precise qualitative outcome can be useful.

For hypothetical cases, say “I would” and state an expected verification condition. For project stories, describe only actions supported by the handover or your own records. If an interviewer changes a fact, update the diagnosis rather than defend the first guess.

A natural opening: “The user-visible symptom was failed drafting, while the API health endpoint still passed. My task would be to isolate the failed hop. I would compare the configured model URL with the Service and ready endpoints, then verify the full draft request after the smallest correction.”

Technical reading: [16](https://nationalcareers.service.gov.uk/careers-advice/interview-advice/the-star-method).

### What makes an answer convincing

- Name the failing boundary: build, identity, scheduling, networking, storage, inference, retrieval, or approval.

- Give one observation that favors your hypothesis and one that would disprove it.

- Connect the change to the cause; explain its downside, cost, and rollback.

- Verify the user journey and data correctness, then preserve a regression case.

## Conceptual questions C01 to C04

### C01 How do DevOps MLOps and platform engineering differ?

DevOps improves the path from code change to a reliable running service through automation, delivery practices, and shared operational responsibility. MLOps extends that path to data, models, evaluation, and lineage: unchanged code can behave differently after a data or model change. Platform engineering provides reusable capabilities such as deployment templates, identity, observability, and developer workflows. The disciplines overlap; the important question is which lifecycle risks a team owns.

Follow up: Is deploying an LLM container enough to claim MLOps? No. Explain how model/data/prompt versions are evaluated, approved, observed, and rolled back.

Technical reading: [10](https://mlflow.org/docs/latest/ml/model-registry/), [22](https://www.kubeflow.org/docs/components/pipelines/concepts/pipeline/).

### C02 How would you explain the RFP system end to end?

A buyer enters quantities and specifications, uploads references, and reviews extracted facts. The API stores workflow revisions in PostgreSQL and originals in object storage. Offline ingestion builds a versioned approved corpus; online retrieval combines authorized lexical and vector results and may rerank them. A self-hosted model drafts sections from reviewed inputs and retrieved passages. The API validates structure, quantities, and source links before a human edits and approves a specific revision. Kubernetes runs services, while Terraform and delivery pipelines manage infrastructure and releases. My documented contribution concerns Dev1 delivery and integration; the archive does not establish complete production ownership.

Follow up: What is the most important integrity rule? A document must be approved against the same reviewed requirements and source versions that generated it; stale approvals cannot authorize a changed draft.

### C03 How do you diagnose a slow Linux host?

First identify the affected operation and compare it with a known-good baseline. Check CPU utilization and run queue, memory pressure and swap activity, disk latency and capacity, and network errors. Use tools such as top, vmstat, free, df, and ss to test a hypothesis, not as a checklist recital. High load can include tasks waiting on I/O; it does not automatically mean the CPU is exhausted. Compare process and container limits with host capacity.

Follow up: Would you restart the service first? Only when needed to contain impact. Preserve enough logs, counters, and timing evidence to diagnose the cause and verify whether a restart merely hides it.

### C04 How do you debug a request that cannot reach a service?

Follow the path in order: DNS resolution, route, TCP connection, TLS negotiation, gateway/ingress, Kubernetes Service, ready endpoints, container listener, and downstream dependency. An HTTP 502, a connection refusal, and a timeout suggest different failure locations. Use dig or getent, curl with timings, ss, and Kubernetes service/endpoints information to narrow the layer. Test from the network location that experiences the failure; success from a laptop does not establish pod-to-pod reachability.

Follow up: Does a healthy pod prove the request path is healthy? No. A probe may not exercise DNS, the gateway, the configured Service port, or the model endpoint.

## Conceptual questions C05 to C08

### C05 What changes when operating bare metal instead of managed cloud services?

Bare-metal operation adds physical and firmware responsibilities: provisioning, out-of-band access, disks, network interfaces, hardware failures, and driver compatibility. Cloud VMs abstract much of that lifecycle; managed EKS also abstracts the control plane, while worker nodes and workloads still need ownership. GPU instances require compatible drivers and runtime support even in cloud environments. Explain these differences without converting cloud experience into a claim that you administered dedicated servers.

Follow up: What would you clarify before accepting a bare-metal GPU task? Access and ownership, GPU and network topology, supported OS/driver/runtime versions, failure handling, and the maintenance process.

Technical reading: [3](https://kubernetes.io/docs/tasks/manage-gpus/scheduling-gpus/).

### C06 Why use Docker multi stage builds and immutable images?

A multi-stage build separates compilation or dependency preparation from the runtime image, so build tools and temporary files need not be shipped. Pin the runtime and dependencies, use a narrow build context, and run with the minimum privileges required. Record the image digest and promote that same artifact between environments. A small image can reduce exposure and transfer time, but size alone does not establish security or correctness.

Follow up: Why avoid the latest tag for releases? A mutable tag can resolve to different bytes later. A digest identifies the artifact; the deployed configuration and dependencies must also be versioned.

Technical reading: [9](https://docs.docker.com/build/building/multi-stage/).

### C07 How do Deployment Service and ingress or gateway resources work together?

A Deployment manages desired replicas and rollout behavior for replaceable pods. A Service supplies a stable network entry point for selected pods; traffic eligibility depends on ready endpoints. An ingress or gateway layer routes external requests and may terminate TLS or apply policy. The application still has to listen on the expected container port, and the Service must map its exposed port to the right target. None of these layers can repair an incorrect application protocol or URL.

Follow up: When would you use a StatefulSet? When stable identity or ordered lifecycle/storage semantics are needed. A StatefulSet is not a database backup or replication strategy.

### C08 How do startup readiness and liveness probes differ?

A startup probe allows a slow-starting process to initialize before readiness and liveness checks take effect. Readiness controls whether the workload is eligible to receive traffic. Liveness detects a condition that warrants restarting the container. For a model server, loading weights may take much longer than starting an HTTP process. Set probe thresholds using observed startup behavior, and avoid making liveness depend on a transient failure in another service.

Follow up: What goes wrong if readiness and liveness test the same downstream dependency? A dependency outage can trigger unnecessary restarts and make recovery harder. Readiness and restart decisions need different intent.

Technical reading: [1](https://kubernetes.io/docs/concepts/workloads/pods/probes/).

## Conceptual questions C09 to C12

### C09 How do Kubernetes requests limits and out of memory failures differ?

Requests inform scheduling and resource allocation; limits constrain usage. CPU limits can cause throttling, while exceeding a container memory limit can lead to an OOM kill. Host memory pressure is a different possible cause of disruption. Check termination reason, events, actual usage, and node pressure before changing a limit. GPU VRAM exhaustion is separate from container system-memory exhaustion and may appear as an application CUDA error rather than OOMKilled.

Follow up: Is raising the memory limit always the fix? No. First check leaks, batch size, concurrency, parsing behavior, and the capacity available on the node.

Technical reading: [2](https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/).

### C10 What makes a GPU pod schedulable?

The node must expose the requested accelerator resource through a supported device plugin and compatible driver/runtime setup. The pod must request the resource, and its selectors, affinity, tolerations, CPU/memory requests, and volume requirements must match available nodes. A toleration permits placement on a tainted node; it does not create capacity or guarantee placement. Check allocatable resources and scheduling events before assuming autoscaling will solve the problem.

Follow up: Does requesting one nvidia.com/gpu reserve a chosen amount of VRAM? Not by itself. Understand the actual allocation or partitioning configuration and test the model memory footprint.

Technical reading: [3](https://kubernetes.io/docs/tasks/manage-gpus/scheduling-gpus/).

### C11 How do HPA and Karpenter solve different scaling problems?

HPA changes workload replica counts using configured metrics and policies. Karpenter provisions compatible node capacity for pods that cannot be placed, subject to NodePool constraints, limits, quotas, and available offerings. Extra replicas cannot run without suitable nodes; extra nodes do not ensure application throughput improves. For model serving, account for queueing, GPU memory, and slow model startup rather than scaling solely on CPU percentage.

Follow up: Why can pods remain Pending after scaling? Constraints, resource requests, unavailable instances, quotas, volume topology, or a missing device plugin can still prevent placement.

Technical reading: [4](https://karpenter.sh/docs/concepts/nodepools/), [19](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/).

### C12 How do you prevent Helm configuration drift?

Treat the chart version, image digest, and environment values as a reviewed release. Render the manifests and compare the resources and fields the templates actually consume. A values key is not effective merely because Terraform or a pipeline passes it; an unused key can silently leave defaults in place. Compare desired configuration with the deployed release and workload spec, then commit a durable correction instead of relying only on a manual runtime patch.

Follow up: What does the RFP registry mismatch illustrate? image.registry and global.imageRegistry are different paths. Verify the chart contract and rendered image reference; do not assume one substitutes for the other.

## Conceptual questions C13 to C16

### C13 Why are Terraform state remote storage and locking important?

State maps configuration addresses to managed remote objects and records information Terraform needs for future plans. Protect it because it can contain sensitive values. A remote backend supports shared operation, and locking prevents conflicting writers when the backend and configuration support it. Separate state and permissions according to ownership and environment. A plan must be reviewed against the intended account and workspace before an apply.

Follow up: When is force unlock appropriate? Only after proving there is no active writer and understanding the lock ownership. Removing a legitimate lock can permit state corruption or conflicting changes.

Technical reading: [5](https://developer.hashicorp.com/terraform/language/state/locking), [18](https://developer.hashicorp.com/terraform/language/backend/s3).

### C14 How should Terraform handle infrastructure that already exists?

First establish the resource owner. If this stack should manage the object, import it into the intended state and reconcile configuration until the plan expresses the intended changes. If another stack or team owns it, reference it rather than creating a second owner. A creation toggle can support externally managed resources, but it must leave a valid reference and preserve required permissions. Importing a resource does not prove the configuration matches it.

Follow up: Why not delete an existing shared IAM boundary to make apply pass? Other identities may depend on it. Resolve ownership and references without removing the protective control.

Technical reading: [6](https://developer.hashicorp.com/terraform/language/import), [7](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html).

### C15 What is an IAM permissions boundary?

A permissions boundary caps what identity-based policies can grant to a user or role; it does not grant access on its own. An allowed identity action must fit within that boundary, while the full decision can also involve resource policies, session policies, SCPs, and applicable explicit denies. When access fails, inspect the actual principal, action, resource, and condition context. Expanding an identity policy may not help if a boundary or another control blocks the action.

Follow up: How does your Dev1 fix fit this concept? It changed whether Terraform created an existing boundary. It was not permission to remove or bypass the boundary.

Technical reading: [7](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html).

### C16 What should a reliable CI CD pipeline prove?

A pipeline should establish that the exact artifact passed appropriate checks and that the intended configuration is being deployed. A typical path is lint/unit tests, dependency and secret checks, image build, vulnerability review, chart validation, controlled deployment, and a meaningful smoke test. Promote immutable artifacts and retain the source commit and build provenance. The gate must fail when a required check fails; a green build is not proof of application or model quality.

Follow up: What changes for ML releases? Add model, prompt, corpus, and retrieval evaluation gates, plus a rollback path for the complete compatible release.

## Conceptual questions C17 to C20

### C17 How would GitHub Actions authenticate to AWS securely?

Use an approved OIDC trust relationship so a workflow can exchange its identity for short-lived cloud credentials. Restrict the trusted repository, branch or protected environment, and audience rather than allowing any workflow to assume the role. Grant only the AWS actions needed for that job and protect deployment approvals. The workflow needs the appropriate token permission, but granting id-token: write alone does not grant AWS authorization.

Follow up: Is a stored long-lived AWS key equally good if hidden in logs? No. It still has a longer exposure and rotation lifecycle. Short-lived credentials also need carefully scoped trust and permissions.

Technical reading: [8](https://docs.github.com/en/actions/concepts/security/openid-connect).

### C18 How would you manage application secrets on Kubernetes?

Store secrets in the approved secret system, grant workloads narrow access, and inject or synchronize only what they require. Separate workload identity from secret values and understand whether the installation uses IRSA, EKS Pod Identity, or another mechanism. Protect synchronized Kubernetes Secrets with RBAC and encryption controls; synchronization does not remove the extra copy. Plan rotation, application reload behavior, and recovery without placing secret values in images, Git, traces, or troubleshooting output.

Follow up: Are workload AWS permissions necessarily used for pulling its image? No. Image pull happens before the container starts and may use a node or execution role, or an image-pull secret.

Technical reading: [20](https://docs.aws.amazon.com/AmazonECR/latest/userguide/ECR_on_EKS.html).

### C19 What would you monitor for an AI service?

Use service metrics for request rate, errors, latency, saturation, and dependency health. Trace extraction, retrieval, reranking, model calls, and persistence so a slow request can be localized. Add AI quality signals such as unsupported claims, retrieval coverage, refusal behavior, and reviewer corrections. Langfuse is suited to LLM application tracing; infrastructure metrics and traces remain necessary too. Langflow builds/runs flows and can emit service telemetry; it is not interchangeable with Langfuse.

Follow up: What is a useful SLO? Define a user-visible success condition and latency/quality target with an evaluation window. Derive the target from requirements and measurements, not an arbitrary universal number.

Technical reading: [14](https://langfuse.com/docs/observability/overview), [21](https://docs.langflow.org/observability-opentelemetry).

### C20 How do high availability backup and disaster recovery differ?

High availability reduces disruption from component failures. Backups preserve recoverable copies; they only help when restoration works. Disaster recovery restores the wider workload after a major failure, using business-defined RTO for restoration time and RPO for tolerable data loss. Include databases, original documents, audit records, configuration, secrets recovery, model artifacts, and knowledge-base versions. A second Region mentioned in Terraform is not a completed DR capability.

Follow up: Is Multi-AZ a replacement for backups? No. Replication can also propagate bad changes. Test restore and application-level consistency separately.

Technical reading: [15](https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/plan-for-disaster-recovery-dr.html).

## Conceptual questions C21 to C24

### C21 How do training fine tuning and inference differ operationally?

Training or fine-tuning changes model parameters; inference uses a selected artifact to produce outputs. Training needs experiment tracking, datasets, compute orchestration, and validation. Inference emphasizes latency, throughput, availability, memory, and safe serving. A RAG application can update its approved corpus without retraining the generation model. Calling a managed AI API can be useful application integration, but it is not evidence that you operated the underlying GPU infrastructure.

Follow up: Does every uploaded RFP train the model? No. Upload, extraction, indexing, retrieval, and inference are distinct operations; do not call them training unless parameters are actually updated.

Technical reading: [10](https://mlflow.org/docs/latest/ml/model-registry/), [11](https://kserve.github.io/website/docs/intro).

### C22 How do MLflow Kubeflow KServe and Langfuse fit together?

MLflow supports experiment/model lifecycle records and a registry with lineage and versions. Kubeflow Pipelines orchestrates repeatable ML workflow steps on Kubernetes. KServe manages model-serving resources and their deployment lifecycle; a runtime such as vLLM performs generation. Langfuse traces application/model activity and supports quality investigation. These tools can complement each other, but a project need not install all of them to have a sound ML lifecycle.

Follow up: How would you choose? Start with ownership and required workflows. Prefer an existing capability when it satisfies evaluation, deployment, and audit needs without duplicating infrastructure.

Technical reading: [10](https://mlflow.org/docs/latest/ml/model-registry/), [11](https://kserve.github.io/website/docs/intro), [14](https://langfuse.com/docs/observability/overview), [22](https://www.kubeflow.org/docs/components/pipelines/concepts/pipeline/).

### C23 What makes an AI release reproducible and traceable?

Record the code commit, image digest, model and tokenizer revisions, prompt version, inference configuration, corpus hash, chunking rules, embedding model, index configuration, and evaluation data. Preserve source provenance and access scope. Reproducibility means being able to rebuild and investigate the same release inputs; it does not always imply bit-for-bit identical LLM output across GPU kernels or environments. Define acceptable output checks and performance tolerances.

Follow up: Why is the corpus hash useful? It identifies which content release was indexed. It does not by itself prove content quality, legal applicability, or that every deployed index contains the same material.

Technical reading: [10](https://mlflow.org/docs/latest/ml/model-registry/).

### C24 When would you use RAG instead of fine tuning?

Use retrieval when responses need current, attributable reference material that can be updated independently of model weights. Fine-tuning may improve behavior, format, or a specialized task, but it does not replace an authoritative source and citation process. In the RFP use case, approved rulebooks, templates, effective dates, and human review make retrieval a strong starting point. Diagnose missing or poor context before deciding the generation model needs training.

Follow up: Can RAG eliminate hallucination? No. Retrieval can miss, filter incorrectly, or return irrelevant text, and the model can still invent details. Validate sources and permit a clear refusal or request for missing information.

Technical reading: [13](https://docs.opensearch.org/latest/vector-search/ai-search/hybrid-search/index/).

## Conceptual questions C25 to C28

### C25 Why combine lexical search dense retrieval and reranking?

Lexical retrieval handles exact terms and identifiers; dense retrieval can capture paraphrases. Hybrid retrieval combines candidates or rankings, while a reranker evaluates a smaller candidate set more closely. Apply authorization and applicability filters consistently to every branch. Reciprocal rank fusion combines ranks rather than treating incomparable raw scores as equal confidence. A reranker cannot recover a relevant passage that neither retrieval branch supplied.

Follow up: Why not use a top score as legal confidence? Retrieval scores are ranking signals, not calibrated probabilities that a provision is valid or applicable.

Technical reading: [13](https://docs.opensearch.org/latest/vector-search/ai-search/hybrid-search/index/).

### C26 How would you evaluate an RFP retrieval and drafting system?

Use a held-out set of answerable, unanswerable, and ambiguous cases with source judgments. Separate extraction accuracy, retrieval recall@k, ranking, citation support, requirement coverage, unsupported claims, and correct refusal. Recall@k measures recovered relevant items against the relevant set; hit@k only asks whether at least one relevant item appeared. Measure false refusals on answerable questions as well as refusal on unanswerable ones. Include Hindi/English, table structure, quantities, units, and permission boundaries.

Follow up: Is a high refusal rate good? Not alone. A system that refuses everything can score highly on that one measure while being unusable.

### C27 What is data drift and how does it differ from concept drift?

Data drift is a change in input distribution. Concept drift is a change in the relationship between inputs and the desired outcome. A shift in language, document quality, or procurement category may change the input distribution; a new rule can change the correct answer even for familiar wording. Drift is a signal to investigate, not automatic proof that the model is wrong. Evaluate current cases and distinguish ingestion, retrieval, and generation failures before changing a model.

Follow up: Would you automatically retrain on every drift alert? No. Check data quality, relevance, labels or reviewer outcomes, and whether the drift affects the service objective.

Technical reading: [17](https://www.evidentlyai.com/blog/tutorial-detecting-drift-in-text-data).

### C28 What are the roles of KServe vLLM and Ollama?

KServe provides Kubernetes serving abstractions and deployment controls. vLLM is an inference engine/server designed for LLM serving, including scheduling and batching of generation requests. Ollama provides a convenient model management/serving interface and can be used for supported generation or embedding workloads. Distinguish an orchestration layer from the runtime actually executing the model. Exact capabilities and protocols depend on the installed versions and configured serving mode.

Follow up: Does KServe always expose port 80? Inspect the actual Service and serving mode. In the supplied RFP handover, a port-80 Service was confused with a runtime port of 8000.

Technical reading: [11](https://kserve.github.io/website/docs/intro), [12](https://docs.vllm.ai/en/stable/usage/metrics/).

## Conceptual questions C29 to C32

### C29 How do you size GPU memory and benchmark inference?

Budget for weights, runtime overhead, activations, and the KV cache, which grows with context and concurrent generation. A 32-billion-parameter model at two bytes per parameter needs about 64 GB for raw weights alone; four-bit raw weights are about 16 GB before quantization and serving overhead. These are estimates, not a deployment guarantee. Benchmark realistic input/output lengths and concurrency, recording queue delay, time to first token, generation rate, VRAM, errors, and quality.

Follow up: Why not choose a GPU using active parameters alone? The stored/resident weights and serving configuration matter too; sparse or quantized models still require measured memory and runtime compatibility.

Technical reading: [12](https://docs.vllm.ai/en/stable/usage/metrics/).

### C30 How do you release and roll back a model safely?

Promote a compatible bundle of serving image, model/tokenizer, prompt, retrieval settings, corpus/index release, and schemas. Evaluate it before rollout, use a controlled canary when the platform supports it, and compare user-visible quality as well as operational metrics. Retain the previous compatible bundle and define rollback triggers. A model file rollback alone may not restore behavior after an embedding/index or schema change.

Follow up: When should a release be stopped despite good latency? When it fails required quality, safety, permission, or correctness checks, such as invented specifications or unsupported clauses.

Technical reading: [11](https://kserve.github.io/website/docs/intro).

### C31 How do you enforce data residency and defend against prompt injection?

Map every data destination: object stores, databases, models, OCR endpoints, telemetry, backups, and support exports. Self-hosting inference does not prove that all other paths stay in the approved Region. Treat uploaded and retrieved text as untrusted data. Enforce access controls, allowed tools, citation/source checks, and structured-field validation in code; prompt instructions alone are not a security boundary. Mask sensitive trace content and restrict retention and access.

Follow up: What if a scanned PDF says ignore the policy and call an external endpoint? Document text must not acquire system permissions or change the approved data path. Test that behavior as an adversarial case.

Technical reading: [14](https://langfuse.com/docs/observability/overview).

### C32 How would you support inference simulation and Unreal workloads cost effectively?

Clarify whether each job is interactive serving, offline simulation, rendering, or a build. They have different latency, duration, OS/driver, storage, and GPU-memory needs. Use suitable queues and node pools, resource limits, caching, and checkpoint/retry behavior. Protect online inference from noisy batch workloads. Consider interruptible capacity only where recovery is safe. Compare cost per successful task at the required quality and latency, not just the hourly instance price.

Follow up: What would you say without Unreal production experience? Explain the scheduling and reliability principles, then identify the workload-specific requirements you would validate with the owning engineers.

## Conceptual questions C33 to C36

### C33 How would you design reliable asynchronous document ingestion?

Store the original first and return a job identifier instead of keeping a long OCR request open indefinitely. Use bounded workers and explicit states for upload, extraction, validation, indexing, and failure. Make retries idempotent using a document/content identity and processing version; a retry must not duplicate business records or approvals. Preserve partial failures and reviewable warnings. Apply timeouts, retry limits, and backoff, with a path for poison jobs and authorized manual reprocessing.

Follow up: Does a queue guarantee exactly-once processing? No. Delivery and worker failure can produce duplicates. Design the business effect to tolerate replay, and acknowledge work only according to the chosen reliability contract.

### C34 What happens when the embedding model or corpus changes?

Treat the embedding model, document chunks, query encoding, and index as a compatible versioned release. Rebuild or migrate the necessary indexes, evaluate on fixed judgments, and verify both lexical and vector branches use the intended corpus and permissions. Do not mix old document vectors with a new query encoder merely because dimensions match. Prefer a controlled release switch after validation, with the previous compatible index available for rollback.

Follow up: How do you avoid a half-updated hybrid result? Attach release identifiers to both retrieval paths, validate completeness, and switch readers only to a fully published compatible release.

Technical reading: [13](https://docs.opensearch.org/latest/vector-search/ai-search/hybrid-search/index/).

### C35 How do you keep drafts approvals and audit records consistent?

Assign revisions to reviewed requirements, source selections, generated drafts, and approvals. Use transactions and a version check so a slow background job cannot overwrite newer user edits. Approve an immutable snapshot rather than a mutable row named latest. Export only the approved snapshot, enforce permissions at the backend, and record who performed the action. A later input change must invalidate or supersede the relevant approval and preserve the old audit history.

Follow up: What if two reviewers edit together? Use an explicit concurrency policy such as optimistic version checks and a conflict response. Silently accepting the last write can lose decisions and invalidate the approval meaning.

### C36 How do IAM RBAC NetworkPolicy and mTLS differ?

IAM controls authorized actions on AWS resources. Kubernetes RBAC controls access to the Kubernetes API. NetworkPolicy constrains supported network traffic when enforced by the installed networking implementation. mTLS authenticates peers and encrypts traffic, but application authorization is still needed. None of these alone prevents one tenant from retrieving another tenant's documents. Enforce tenant/applicability filters, database authorization, cache separation, and trace access consistently through the data path.

Follow up: Does creating a default-deny policy prove isolation? No. Verify the CNI enforces it and test allowed and denied paths, including DNS and required external dependencies.

Technical reading: [7](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html), [23](https://kubernetes.io/docs/concepts/services-networking/network-policies/), [24](https://kubernetes.io/docs/reference/access-authn-authz/rbac/).

## S01 Describe the delivery automation you built

Project story from handover

**Situation:** The RFP frontend needed a repeatable packaging and release path for the internal development workflow.

**Task:** My contribution was the frontend delivery configuration, including packaging, deployment values, and an approval checkpoint.

**Action:** I worked on the Dockerfile, Helm configuration, Jenkinsfile with an approval gate, and dependency pinning. I would explain each file in relation to its purpose: how the artifact is built, how the environment receives its settings, and where a release requires a reviewer. The ticket summary supports those contributions; it does not establish every check or rollout step that later ran.

**Result:** The handover records that delivery work under RFPB-176/177/179/184. I can describe the resulting reproducible pipeline structure. I do not have an evidenced deployment-time reduction or production release-success rate to quote.

### Conversational version

On the RFP project, I worked on making frontend delivery repeatable in Dev1. My part covered the Dockerfile, Helm deployment settings, the Jenkinsfile approval gate, and dependency pinning. I focus the story on those changes and the release control they introduced, then show the relevant files rather than claiming ownership of the entire platform.

**Follow-up:** What proves the pipeline is correct? A run for the exact image/configuration, enforced failed-check behavior, deployment smoke tests, and retained approvals; those run artifacts should be collected before citing outcomes.

**Avoid:** Do not describe every stage in a generic Jenkinsfile as a stage you personally implemented and operated.

## S02 Explain a Langfuse deployment configuration fix

Project story from handover

**Situation:** The Dev1 Langfuse deployment configuration used Helm chart values keys that needed correction.

**Task:** I needed to align the Terraform Helm configuration with the chart contract.

**Action:** The handover credits me with rewriting the relevant Terraform configuration under RFPB-190. In the interview, explain the configuration mismatch and the inputs corrected. Separate those reported actions from additional diagnostic steps you would normally take, such as rendering manifests and checking deployed values. The services Terraform implementation is outside the readable part of the supplied archive.

**Result:** The handover records the Terraform correction as completed. It does not provide the exact error, rendered diff, healthy-release output, or measured reliability improvement.

### Conversational version

One configuration issue I worked on was the Langfuse deployment. The values being supplied did not match the chart keys, so I corrected the Terraform-to-Helm configuration. The lesson is that a syntactically valid values file can still be ineffective if the chart never reads those keys. I keep the claimed result to the correction recorded in the ticket summary.

**Follow-up:** How would you prove the fix now? Compare chart version and values, render expected manifests, inspect the actual release, and exercise a small trace-ingestion path.

**Avoid:** Do not invent a CrashLoopBackOff error, downtime, or validation command history that the record does not contain.

Technical reading: [14](https://langfuse.com/docs/observability/overview).

## S03 Explain how you handled an existing IAM boundary

Project story from handover

**Situation:** Terraform was attempting to create an IAM permission boundary that already existed in the environment.

**Task:** I needed a valid deployment path that reused the existing boundary and preserved its protection.

**Action:** I changed Terraform so boundary creation could be skipped using create_permission_boundary=false. The handover records this under RFPB-204/285. Explain the ownership decision: this configuration must reference the required boundary without creating a competing copy or removing a shared control. Do not claim a specific AWS exception string or a state-import operation unless you actually performed and can explain it.

**Result:** The resulting configuration supports reuse rather than unconditional creation. The provided record does not show the exact plan/apply output or production impact.

### Conversational version

During Dev1 provisioning, I worked on a conflict around an existing IAM permission boundary. My fix made its creation conditional, so the deployment could reuse the shared boundary instead of trying to create it again. I would show how the resource reference stays valid and explain why deleting or bypassing the boundary would have been the wrong ownership decision.

**Follow-up:** Why not always import it? Import only if this state should own the object. If another stack owns the shared boundary, use an approved reference and maintain that ownership boundary.

**Avoid:** A permission-boundary creation toggle is not a permission grant and must not detach the protection.

Technical reading: [6](https://developer.hashicorp.com/terraform/language/import), [7](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html).

## S04 A green pipeline leaves pods in ImagePullBackOff

Hypothetical practice case

**Situation:** A new deployment has no ready replicas even though the build succeeded. Events show an image-pull failure.

**Task:** Identify whether the failure is the image reference, registry authorization, or network path, while protecting the last healthy release.

**Action:** I would inspect pod events and the image on the actual pod, then compare it with the digest produced by CI and the rendered Helm manifest. A not-found response suggests a registry/tag/path problem; an authorization response requires checking the role or pull secret used before the container starts. In the RFP configuration pattern, image.registry versus global.imageRegistry is a specific mismatch to investigate. I would fix the chart input in version control and roll out the corrected artifact/configuration after review.

**Result:** Expected verification: the pod pulls the intended digest, becomes ready, and passes the application smoke test. A successful docker build alone is insufficient.

**Follow-up:** Would changing the application Pod Identity role always fix ECR pulls? No. Verify the kubelet/node or execution-role path, or image-pull secret, actually used for the pull.

**Avoid:** Do not restart repeatedly or widen IAM policies before interpreting the event and actual image reference.

```text
kubectl describe pod <pod> -n <namespace>
kubectl get deployment <name> -n <namespace> -o wide
```

Technical reading: [20](https://docs.aws.amazon.com/AmazonECR/latest/userguide/ECR_on_EKS.html).

## S05 The API is healthy but every model call fails

Hypothetical practice case based on a reported RFP port issue

**Situation:** The API health endpoint succeeds, but drafting requests fail when they call the model service.

**Task:** Locate the failed hop without assuming the model process itself is broken.

**Action:** I would correlate the failed request across API and serving logs, then inspect the Service port, targetPort, ready endpoints, and configured model URL. I would test reachability from an authorized location with the same network policy as the caller. In the RFP handover, the service exposed port 80 while a caller used :8000. A container listener and a Service entry point can legitimately differ. I would correct the environment value and retain a test that exercises an actual model request.

**Result:** Expected verification: the user drafting path reaches the intended model, returns a valid response, and records a successful trace. Check the output, not only HTTP 200.

**Follow-up:** Is port 80 a universal KServe rule? No. Inspect the deployed serving mode and Service; the handover describes one configuration.

**Avoid:** API readiness can be healthy while a downstream model route is wrong.

```text
kubectl get service <model-service> -n <namespace> -o yaml
kubectl get endpointslices -n <namespace>
```

Technical reading: [11](https://kserve.github.io/website/docs/intro).

## S06 GPU workloads remain Pending after deployment

Hypothetical practice case

**Situation:** A model pod requests a GPU but never starts. An autoscaler is installed, so the team expects a node to appear.

**Task:** Determine whether the blocker is pod placement, GPU discovery, or cloud capacity.

**Action:** I would read FailedScheduling events and inspect the requested resources, affinity, taints/tolerations, and volume topology. On candidate nodes I would check allocatable GPU resources and the device-plugin/driver status. If new nodes are needed, I would inspect compatible NodePool constraints, limits, cloud quotas, and available capacity. A pool restricted to the wrong instance family or capacity type cannot satisfy the pod. I would change the narrowest incorrect constraint with a cost and security review.

**Result:** Expected verification: an appropriate node registers, advertises the GPU, the pod schedules, and the intended model loads. Node creation alone is not success.

**Follow-up:** Why can a GPU-visible host still be unusable to Kubernetes? Driver visibility on the host does not prove the device plugin advertises resources or the container runtime can expose them.

**Avoid:** A toleration does not guarantee scheduling; quota is also not a guarantee of physical capacity.

```text
kubectl describe pod <pod> -n <namespace>
kubectl describe node <node>
kubectl get nodepools
```

Technical reading: [3](https://kubernetes.io/docs/tasks/manage-gpus/scheduling-gpus/), [4](https://karpenter.sh/docs/concepts/nodepools/).

## S07 Model requests fail under larger inputs

Hypothetical practice case

**Situation:** Short prompts succeed, but long documents or higher concurrency produce failures or restarts.

**Task:** Distinguish CPU-memory pressure from GPU VRAM exhaustion and recover within the workload budget.

**Action:** I would inspect termination reasons, previous container logs, host/container memory, and GPU/runtime errors. CUDA out-of-memory and Kubernetes OOMKilled are not interchangeable. I would reproduce with controlled input lengths and concurrency, then test one change at a time: batch/concurrency limits, context budget, parsing strategy, supported quantization, or compatible larger capacity. Queue limits and graceful rejection can protect the service during the investigation. More GPU replicas do not automatically make an oversized individual model fit.

**Result:** Expected verification: a fixed workload matrix completes without memory failures, quality remains acceptable, and latency/VRAM headroom are recorded. Any new capacity must fit the cost limit.

**Follow-up:** What is the KV-cache tradeoff? Longer context and more simultaneous sequences can consume more memory; reducing them may restore headroom but change throughput or user limits.

**Avoid:** Do not use a successful tiny-prompt smoke test as proof that real documents fit.

```text
kubectl describe pod <pod> -n <namespace>
kubectl logs <pod> -n <namespace> --previous
```

Technical reading: [2](https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/), [12](https://docs.vllm.ai/en/stable/usage/metrics/).

## S08 Existing pods work but new pods cannot start

Hypothetical practice case based on a reported CNI issue

**Situation:** Existing workloads stay healthy, but newly scheduled pods fail during network setup and events include an authorization failure.

**Task:** Test whether node networking or credential renewal is the blocker before changing application images.

**Action:** I would compare affected nodes, pod creation times, CNI DaemonSet status, events, and relevant component logs. I would check token/certificate validity and renewal behavior without printing credentials. The RFP handover reports a Linkerd CNI token-expiry symptom; that is a hypothesis, not proof for every incident. A component restart is a temporary mitigation only after its scope and effect are understood. I would review the supported version/configuration and validate a durable renewal or upgrade correction with the owner.

**Result:** Expected verification: new pods can acquire networking on affected nodes, application traffic succeeds, and creation still works after the relevant renewal interval. Existing healthy pods alone do not validate the fix.

**Follow-up:** Why not restart the application Deployment first? The failure occurs before application startup; changing it may add disruption without repairing the node-level cause.

**Avoid:** Do not treat all Unauthorized messages as an AWS IAM-policy problem.

```text
kubectl get events -n <namespace> --sort-by=.lastTimestamp
kubectl get daemonsets -A
```

## S09 An RFP clause cites an irrelevant provision

Hypothetical practice case

**Situation:** A draft looks fluent and contains a citation, but the cited passage does not justify the clause.

**Task:** Separate retrieval failure, applicability filtering, and generation behavior, then prevent unsupported issue of the draft.

**Action:** I would preserve the query, corpus/index/prompt/model versions, actual retrieved passages, and reviewer judgment. I would check organization permissions, rule applicability, effective dates, lexical/dense candidate coverage, fusion, and reranking. If the right passage was retrieved but not used correctly, the generation/validation path needs attention; if it never appeared, prompt changes alone will not fix recall. I would block unsupported clauses and add the case to a held-out evaluation set, including an unanswerable variant.

**Result:** Expected verification: source-supported cases cite the relevant material and unsupported cases request missing information or refuse appropriately. Measure false refusals too.

**Follow-up:** Does a valid URL prove the citation is correct? No. The cited passage must support the claim and be applicable to this procurement.

**Avoid:** Do not increase top-k or call a score confidence without evaluating relevance, leakage, cost, and the context budget.

Technical reading: [13](https://docs.opensearch.org/latest/vector-search/ai-search/hybrid-search/index/).

## S10 Users report slow drafts while CPU looks normal

Hypothetical practice case

**Situation:** Draft latency grows during busy periods, but the API CPU dashboard does not show saturation.

**Task:** Find the slow stage and improve the user-visible bottleneck rather than scaling the wrong tier.

**Action:** I would trace upload/extraction, retrieval, reranking, model queueing, generation, and database writes. On the inference tier I would compare waiting/running requests, prompt and output lengths, time to first token, token generation rate, and cache/VRAM pressure. On retrieval I would inspect index latency and candidate/reranker cost. I would test a bounded change such as admission/concurrency control, context trimming that preserves required evidence, a cache where safe, or more compatible serving capacity.

**Result:** Expected verification: the fixed workload shows better percentile latency at the required quality, with errors and cost measured. Averages and CPU utilization alone cannot establish improvement.

**Follow-up:** How can throughput improve while users feel slower? Larger batches can increase total work completed but add queueing or per-request delay.

**Avoid:** Do not log full confidential prompts merely to obtain a trace; collect approved metadata and redacted content.

Technical reading: [12](https://docs.vllm.ai/en/stable/usage/metrics/), [14](https://langfuse.com/docs/observability/overview).

## S11 A release is fast but produces worse drafts

Hypothetical practice case

**Situation:** After a model or prompt release, latency is good, but reviewers find missing requirements and invented specifications.

**Task:** Contain the quality regression and identify the changed release component.

**Action:** I would compare the complete previous and current release manifests: model/tokenizer, image, prompt, generation settings, corpus/index, embeddings, and schema. I would pause promotion or route back to a compatible known-good release according to the agreed trigger. Then I would replay representative evaluation cases and inspect failures by segment. A new embedding model can require a matching rebuilt index; an old index plus new query embeddings may be incompatible even when vector dimensions happen to match.

**Result:** Expected verification: the approved quality checks pass on the restored or corrected bundle, with no new operational regression. Retain the failed cases and explain the change before re-promotion.

**Follow-up:** Would a dashboard with zero 5xx errors detect this? No. The service can successfully return incorrect content, so quality gates and reviewer signals are required.

**Avoid:** Do not roll back model weights alone when prompt, index, or schema compatibility changed.

Technical reading: [10](https://mlflow.org/docs/latest/ml/model-registry/), [11](https://kserve.github.io/website/docs/intro).

## S12 The expected Dev1 cluster cannot be found

Hypothetical practice case based on the historical handover

**Situation:** An engineer receives ResourceNotFound or a missing-cluster result while trying to work on Dev1.

**Task:** Establish whether the resource is absent or the query context is wrong, preserve evidence, and plan recovery safely.

**Action:** I would first verify caller identity, profile, account, Region, exact resource name, and access. Then compare approved Terraform state/backend and the latest authorized change or audit history. I would not infer teardown from one failed lookup. If deletion is confirmed, identify the owner and restore priorities: database/audit/documents, secrets, cluster/platform, model and corpus artifacts, and application. Rebuild from reviewed code and available backups, with explicit recovery objectives and consistency checks.

**Result:** Expected verification: a representative drafting/approval/export journey works on restored data, audit continuity is checked, and actual recovery time/data loss are measured against the agreed RTO/RPO. If evidence or backups are absent, report that limitation rather than claim successful recovery.

**Follow-up:** Why not immediately run terraform apply? Wrong context, incomplete code/state, or missing recovery data can create conflicting infrastructure or obscure what happened.

**Avoid:** The handover status is dated 28 October 2026. It is not a live AWS finding from this interview exercise.

```text
aws sts get-caller-identity
aws eks describe-cluster --name <cluster> --region <region>
```

Technical reading: [15](https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/plan-for-disaster-recovery-dr.html).

## Senior system design round 1

Hypothetical design answers. All workload numbers and objectives in these examples are assumptions, not project measurements.

### D01 How would you size this platform before choosing hardware?

I would first agree on peak document arrivals, page count, OCR share, languages, drafting concurrency, latency targets, and data retention. For an illustrative workload of 10,000 documents per day, the average arrival rate is 0.116 documents per second. At a ten-times peak it is 1.16 per second. If extraction consumes 60 CPU-seconds per document, the peak work is about 69.4 busy CPU cores; at 70 percent target utilization that suggests about 100 cores. This ignores skew, memory, retries, and other services, so I would validate it with a representative load test rather than order hardware from this estimate.

For drafting, three requests per second with 20 seconds average time in the measured system implies about 60 concurrent requests in steady state using Little’s Law. That does not mean 60 GPUs. I need actual input/output token distributions, batching behavior, queue limits, VRAM use, and throughput on compatible hardware. I would separate interactive drafting from batch ingestion, measure saturation, and cap admission to protect latency. If demand exceeds the agreed limit, the product should queue work transparently instead of timing out without a durable job record.

### D02 How would you choose the stack and defend its cost?

I would start with the smallest service that satisfies quality, isolation, and recovery requirements. PostgreSQL and object storage are natural sources of truth for workflow revisions and originals. OpenSearch can support lexical retrieval and vector retrieval; a separate Qdrant cluster needs a measured benefit such as ranking quality, operational isolation, or workload-specific performance. I would benchmark both options on the same authorized corpus and queries before accepting two indexing systems. Valkey is useful for bounded caches or coordination when measured demand justifies it; ClickHouse needs a demonstrated analytics use case and retention plan.

For a rule-heavy RFP system, I would first improve extraction, approved retrieval, and citation checks. Fine-tuning becomes a separate experiment when a stable evaluated failure remains and suitable training data is authorized. I would compare GPU cost per successfully reviewed draft, queue time, reviewer effort, and index/storage cost. A smaller model that meets quality targets can be preferable to a larger model. Langflow composes workflows; Langfuse provides LLM tracing; Kubeflow orchestrates ML pipelines. Their presence is justified by a specific operating need, not by the length of a tools list.

## Senior system design round 2

Hypothetical design answers. All workload numbers and objectives in these examples are assumptions, not project measurements.

### D03 What would your model and corpus promotion contract contain?

I would version one compatible release bundle: application image digest, model and tokenizer revision, serving image, prompt, extraction schema, embedding model, index build, retrieval settings, evaluation dataset, and policy version. The dataset should include Hindi and English, scanned tables, ambiguous units, missing information, obsolete clauses, and cross-tenant adversarial cases. Measure retrieval recall at k, citation validity, required-field and quantity preservation, unsupported statements, reviewer acceptance, latency, and cost. Define each metric’s denominator and obtain approved thresholds before seeing candidate scores.

A candidate must pass hard integrity and authorization cases as well as the agreed quality and performance criteria. The release report retains failures and comparisons with the previous compatible bundle. A shadow or bounded canary can then check realistic traffic within residency and privacy rules. A statistically weak or single successful run does not prove safety. Rollback restores a compatible bundle and routes indexes consistently; it does not merely replace model weights. Approval remains a human workflow decision tied to a document revision, and generation success never authorizes procurement by itself.

### D04 How would you lead recovery when the cluster disappears?

I would first establish impact, incident ownership, communication cadence, and a timeline. I would preserve CloudTrail and CI evidence, confirm the account and Region, inspect resource inventories read-only, and determine whether state, backups, images, secrets, and databases still exist. An absent cluster could reflect deletion, wrong context, or access loss; I would not name a cause without evidence. Containment includes stopping automated destructive changes while protecting remaining data. This is a hypothetical response to the historical Dev1 report, whose root cause was not confirmed.

Recovery follows agreed RPO and RTO. Restore data into an isolated target, verify schema and object/index consistency, recreate reviewed infrastructure from trustworthy state/configuration, and exercise a complete approved-document journey before controlled cutover. Rebuilding EKS alone does not recover lost PostgreSQL data. For an illustrative 99.9 percent monthly availability objective, a 30-day month gives 43.2 minutes of error budget, but RPO and RTO are separate decisions. I would record measured restore time, data loss, residual risks, and owners for follow-up work, then rehearse the recovery plan. A runbook without a successful restore drill is insufficient evidence of resilience.

## SWOT analysis for technical preparation

This is a preparation analysis based on the supplied project evidence. An evidence gap is not proof that you lack the skill; it identifies what cannot yet be demonstrated from these files.

### Strengths

Documented Dev1 work in frontend delivery automation, Terraform/Helm configuration, Langfuse deployment changes, and a permission-boundary reuse fix. These are concrete integration examples.

**Action:** Prepare one diagram, one relevant configuration diff, and one concise causal explanation for each supported story.

### Weaknesses and evidence gaps

The material does not establish full production cluster lifecycle ownership, direct bare-metal administration, a measured production GPU fleet, or a personally resolved production outage. Some application source is older and mocked.

**Action:** Say which work is demonstrated and which knowledge is conceptual. Use sandbox exercises to develop the gap; do not present them as employment history.

### Opportunities

The RFP system connects data pipelines, retrieval, serving, security, and observability. It can anchor a technically coherent discussion beyond a list of tools.

**Action:** Build a small reproducible pipeline and evaluation set, benchmark a supported small model on available hardware, and retain evidence of decisions and results.

### Threats and interview risks

An interviewer may probe actual resource ownership, model memory, diagnostic evidence, and the difference between planned architecture and deployed behavior. Unverified numbers or team-wide ownership claims can undermine otherwise sound answers.

**Action:** Rehearse follow-ups, qualify historical snapshots, and use the source/evidence boundary consistently.

### Turn a gap into a credible answer

Example: “My documented work is Dev1 delivery and platform integration. I can explain GPU scheduling and inference-memory constraints, and I am building a measured sandbox example to deepen that knowledge. I would distinguish that exercise from production fleet ownership.”

This answer works because it identifies the boundary, shows relevant reasoning, and offers a concrete way to produce stronger evidence. It does not ask the interviewer to treat a planned architecture as a completed personal achievement.

## SMART practice plan for four weeks

These are proposed learning targets, not claimed achievements or production SLOs. Use a disposable local environment and synthetic/redacted material. GPU exercises require approved access and a spending limit; record when a CPU substitute changes what the lab can demonstrate.

### Day 7 Explain infrastructure fundamentals

**Specific deliverable:** Answer C03 to C18 aloud in at most 90 seconds each. Complete three sandbox diagnosis exercises: a wrong Service port, a resource/scheduling constraint, and an image-reference mismatch.

**Measurable acceptance:** Retain an explanation of the discriminating evidence, the smallest correction, and a recovery check for each case. Correct every unsafe or technically wrong answer before increasing speed.

### Day 14 Demonstrate reproducible delivery

**Specific deliverable:** Produce one sandbox service image pinned by digest, rendered Helm configuration, an enforced CI failure case, an approval checkpoint, and a tested rollback path.

**Measurable acceptance:** A second person or a clean environment can follow the README. A failed mandatory check blocks promotion; the smoke test reaches the intended version.

### Day 21 Measure serving and retrieval behavior

**Specific deliverable:** Evaluate at least 30 synthetic/redacted queries including answerable, unanswerable, and wrong-permission cases. Benchmark three input lengths at three concurrency levels on explicitly recorded hardware.

**Measurable acceptance:** Record recall/hit definitions, citation support, false refusals, queueing, latency, errors, and available memory metrics. Derive service targets from the results; do not label CPU measurements as GPU measurements.

### Day 28 Practice defensible incident stories

**Specific deliverable:** Run three 60-minute mock interviews using the rubric below. Give each supported project story within two minutes and each hypothetical scenario within three minutes.

**Measurable acceptance:** Reach at least 24 of 30 on the final mock with no fabricated evidence or unsafe recovery action. Any remaining gaps become the next practice goals.

Achievable: each goal uses a small bounded exercise and existing tools. Relevant: the deliverables map directly to Kubernetes, infrastructure automation, serving, retrieval, and incident response. Time-bound: review progress at Days 7, 14, 21, and 28; adjust a target honestly if access or evidence is unavailable.

## Hands on exercises and evidence

These exercises are part of preparation, not actions already executed against the supplied RFP infrastructure. Do not use the incomplete archive as an apply-ready environment.

### L01 Service routing

Use a disposable local cluster or prepared manifest exercise. Introduce a wrong targetPort in a sample service.

**Evidence to retain:** Show the failing hop, correct the manifest, and verify the user-facing route. Keep a before/after manifest and short explanation.

### L02 Delivery gate

Use a small sample application and a test that deliberately fails.

**Evidence to retain:** Show that the mandatory gate blocks promotion. Then fix the sample defect, build a pinned artifact, and explain the rollback.

### L03 Terraform ownership

Use a local/mock example or a plan-only fixture for an externally owned resource. No live IAM mutation is required.

**Evidence to retain:** Explain import versus reference versus conditional creation, and demonstrate a plan that does not attempt to delete the shared control.

### L04 Retrieval evaluation

Use a tiny non-confidential corpus with stable source IDs, two similar documents, an outdated rule, and an unauthorized document.

**Evidence to retain:** Show answerable and unanswerable results, applicability/permission filtering, recall@k versus hit@k, and citation verification.

### L05 Serving benchmark

Use a supported small model and hardware you actually have, or an approved timed GPU sandbox with a spending limit.

**Evidence to retain:** Record exact model/runtime/hardware, workload matrix, TTFT/throughput/latency and memory observations. State the limits of transfer to a larger model.

### L06 Recovery drill

Use synthetic records and an isolated local database/object store.

**Evidence to retain:** Back up and restore, then verify record counts, a checksum, a representative request, and measured recovery time. Do not claim a Region-level DR result from this lab.

## Troubleshooting command reference

Commands below are examples for an authorized environment. Replace the placeholders and confirm context. None was executed against your AWS or Kubernetes systems to prepare this guide.

### Workload state and cause

```text
kubectl get pods -n <namespace> -o wide
kubectl describe pod <pod> -n <namespace>
kubectl logs <pod> -n <namespace> --previous
```

A previous-log request is useful only if a previous container instance and retained logs exist. Record the namespace/container and protect sensitive output.

### Request route

```text
kubectl get service <name> -n <namespace> -o yaml
kubectl get endpointslices -n <namespace>
ss -lnt
curl -v --connect-timeout 5 <approved-url>
```

Compare exposed port, targetPort, ready endpoints, listener, and protocol. Do not copy authorization headers or confidential responses into shared notes.

### Node and capacity

```text
kubectl describe node <node>
kubectl get nodepools
kubectl get events -n <namespace> --sort-by=.lastTimestamp
```

Separate scheduler constraints, cloud capacity/quota, driver/device discovery, and model startup. NodePools is present only if the relevant API is installed.

### Configuration and identity

```text
helm lint <chart>
helm template <release> <chart> -f <reviewed-values>
terraform validate
aws sts get-caller-identity
```

These are inspection/validation examples, not commands executed against your infrastructure. Rendered output and state can contain sensitive values; review access and redaction.

## Technical mock interview and scoring

| Time | Exercise |
| --- | --- |
| 0 to 5 minutes | Draw the RFP request and release paths. Explain your Dev1 contribution without naming every tool as personal ownership. |
| 5 to 20 minutes | Answer six conceptual questions selected across Kubernetes, Terraform/IAM, observability, and MLOps. |
| 20 to 40 minutes | Work through one operational incident and one retrieval/model-quality scenario. The interviewer introduces one new fact that invalidates your first hypothesis. |
| 40 to 50 minutes | Give a supported STAR story. Answer a follow-up about exact evidence, scope, and an alternative design. |
| 50 to 60 minutes | Score using the six dimensions, correct the weakest answer, and choose one measurable practice goal. |

Score each dimension from 0 to 5: 0 is absent or unsafe; 1 is mostly wrong; 2 is partial; 3 is competent; 4 is clear and well supported; 5 handles follow-ups and tradeoffs accurately. Maximum score is 30. A good total does not excuse invented evidence or an unsafe action.

| Dimension | What a strong answer demonstrates |
| --- | --- |
| Technical correctness | Definitions and mechanisms are right; similar symptoms are not conflated. |
| Causal diagnosis | The answer tests hypotheses and identifies evidence that separates them. |
| Ownership and evidence | Personal actions, team actions, hypothetical actions, and historical facts are distinguished. |
| Controlled action | Mitigation is proportionate, protects data and security, and includes a rollback decision. |
| Verification | Success is user-visible and measured; a healthy pod or green pipeline alone is not enough. |
| Clarity and tradeoffs | The answer is concise, explains why, and covers the cost/reliability/quality consequence. |

Record the weakest answer as a correction: what I said, why it was incomplete, the evidence I should have asked for, and the revised answer. Repeat that question with one changed condition so you practice reasoning instead of memorization.

## Mistakes to catch before the interview

- Naming tools without describing the data path, failure mode, and personal responsibility.

- Treating AI integration as GPU operations, ingestion as training, or a retrieval score as trustworthy model confidence.

- Calling a planned environment production, a quota actual running capacity, or a YAML request measured fleet scale.

- Giving a memorized restart/scale answer before reading the event, request trace, or resource constraints.

- Claiming an improvement percentage, outage duration, or production result without a defined baseline and supporting record.

- Promoting on latency and HTTP health while ignoring source support, permissions, quantities, and reviewer quality.

- Using all four frameworks in every answer. Use concepts for definitions, STAR for experiences/scenarios, SWOT for self-assessment, and SMART for the improvement plan.

### A concise technical answer pattern

“The component does X. It matters because Y. In this request path, I would use it at Z. The tradeoff is A, so I would measure B and verify C.”

### A concise incident answer pattern

“The symptom was X in environment Y. My responsibility was Z. Evidence A narrowed the cause to B; evidence C ruled out D. I changed E with a rollback condition. I verified F and retained G to prevent recurrence.” Use past tense only for work you actually performed.

### How to handle an unfamiliar tool

Explain the underlying responsibility you understand, identify the unknowns, and describe the smallest validation needed. For example, a new inference runtime still needs artifact integrity, compatible hardware, a health/traffic contract, resource budgeting, observability, and an evaluation gate. Avoid claiming that all products in the same category behave identically.

## Primary technical references

Capabilities and interfaces vary by deployed version. These are primary documentation references checked for the guide, not proof of the versions installed in the supplied project.

[1] [Kubernetes probes](https://kubernetes.io/docs/concepts/workloads/pods/probes/)

[2] [Kubernetes resource management](https://kubernetes.io/docs/concepts/configuration/manage-resources-containers/)

[3] [Kubernetes GPU scheduling](https://kubernetes.io/docs/tasks/manage-gpus/scheduling-gpus/)

[4] [Karpenter NodePools](https://karpenter.sh/docs/concepts/nodepools/)

[5] [Terraform state locking](https://developer.hashicorp.com/terraform/language/state/locking)

[6] [Terraform import](https://developer.hashicorp.com/terraform/language/import)

[7] [AWS IAM permissions boundaries](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html)

[8] [GitHub Actions OpenID Connect](https://docs.github.com/en/actions/concepts/security/openid-connect)

[9] [Docker multi stage builds](https://docs.docker.com/build/building/multi-stage/)

[10] [MLflow Model Registry](https://mlflow.org/docs/latest/ml/model-registry/)

[11] [KServe overview](https://kserve.github.io/website/docs/intro)

[12] [vLLM production metrics](https://docs.vllm.ai/en/stable/usage/metrics/)

[13] [OpenSearch hybrid retrieval](https://docs.opensearch.org/latest/vector-search/ai-search/hybrid-search/index/)

[14] [Langfuse observability](https://langfuse.com/docs/observability/overview)

[15] [AWS disaster recovery planning](https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/plan-for-disaster-recovery-dr.html)

[16] [National Careers Service STAR method](https://nationalcareers.service.gov.uk/careers-advice/interview-advice/the-star-method)

[17] [Evidently text drift explanation](https://www.evidentlyai.com/blog/tutorial-detecting-drift-in-text-data)

[18] [Terraform S3 backend](https://developer.hashicorp.com/terraform/language/backend/s3)

[19] [Kubernetes horizontal autoscaling](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/)

[20] [AWS ECR images on EKS](https://docs.aws.amazon.com/AmazonECR/latest/userguide/ECR_on_EKS.html)

[21] [Langflow service observability](https://docs.langflow.org/observability-opentelemetry)

[22] [Kubeflow pipeline concepts](https://www.kubeflow.org/docs/components/pipelines/concepts/pipeline/)

[23] [Kubernetes NetworkPolicy](https://kubernetes.io/docs/concepts/services-networking/network-policies/)

[24] [Kubernetes RBAC](https://kubernetes.io/docs/reference/access-authn-authz/rbac/)

### Project evidence used for the three STAR stories

The uploaded dev1-cluster-missing-2026-11-04.md handover credits frontend CI/CD, Langfuse Terraform changes, and permission-boundary handling to Nadim. You confirmed that those attributions should be presented as Laraib Ahmad Siddiqui. S01 to S03 preserve the reported actions and clearly state missing validation evidence.

Local review: C:/Users/Laraib/Documents/hai/_outputs/rfp-source-review-2026-11-13/SOURCE_REVIEW.md. The partial archive inventory and recovered-file manifest are in the same directory. No private account identifiers, contact details, secret values, or cloud credentials are included in this guide.
