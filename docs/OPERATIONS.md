# Delivery, evaluation and recovery

This is an operating contract to implement and validate, not a claim that all controls already run. Current CI verifies the local app and the recovered frontend; it does not provision AWS or demonstrate GPU serving and disaster recovery.

## Promotion gates

| Gate | Required evidence |
| --- | --- |
| Source | Reviewed diff, no secrets/state/caches, exact commit and dependency lockfiles. |
| Application | Workflow tests, revision/approval integrity, upload limits and tenant authorization tests. |
| Retrieval | Authorized golden queries, recall at k, version applicability and index compatibility. |
| Generation | Required-field coverage, preserved quantities/units, source support, refusal and prompt-injection cases. |
| Performance | Representative Hindi/English scans and token lengths; tail latency, queue saturation, errors, VRAM and cost. |
| Release | Immutable images and compatible model/corpus/prompt bundle; approved environment plan and rollback bundle. |
| Recovery | Isolated restore drill verifies data consistency and full approval/export journey within agreed RPO/RTO. |

Define denominators, slices and thresholds with product owners before comparing candidates. Include Hindi and English, poor scans, tables, missing facts, obsolete rulebooks and cross-tenant attempts. A retrieval score is not a legal confidence score. Keep failed cases and reviewer outcomes. Drift alerts trigger investigation; automatic retraining is not a default response.

## Observability and objectives

Track request/job ID across API, extraction, retrieval and model traces. Record release versions, queue time, extraction failures, retrieval empty-result rate, first-token time, generation time, token counts and user-visible error rate. Mask prompt/document content and enforce trace retention and access rules. Infrastructure dashboards should also cover database saturation, object-store errors, index lag, node pressure and GPU memory.

Agree an SLI definition first, then set an SLO; do not count a passing `/health` probe as a successful RFP. Separate drafting availability, successful approval/export, latency and quality. An illustrative 99.9% objective permits 43.2 minutes of unavailability in a 30-day month; it is not this project's measured objective. RPO describes acceptable data loss; RTO describes recovery time. They require separate approval and restore evidence.

## Diagnose before changing

1. Establish environment, affected operation, impact and start time. Compare with the last known-good release.
2. Follow DNS → route → TCP/TLS → ingress/gateway → Service → ready endpoints → listener → dependency. Test from the failing network location.
3. For Pending GPU pods, inspect resource requests, allocatable devices, driver/device plugin, selectors, taints, quota and compatible capacity. A toleration does not create capacity.
4. For model failures, distinguish system-memory OOM, GPU VRAM exhaustion, queue overload and runtime incompatibility. Preserve evidence before a restart.
5. Correct the failing boundary with a rollback condition. Verify the complete user journey and its data, then retain a regression case.

The historical Dev1 handover reports a model URL using runtime port 8000 where a Service exposed port 80, chart values using the wrong registry key, and permission-boundary ownership issues. These examples guide hypotheses; they do not prove the current configuration has the same failures.

## Missing-cluster recovery

The handover reports a working Dev1 cluster in October followed by missing EKS/RDS/load-balancer resources. Root cause was unconfirmed. No live AWS verification was performed for this repository.

Preserve audit and CI evidence, verify account/Region/context and access, inventory remaining resources read-only, and stop conflicting automation. Determine which database snapshots, objects, images, state and secrets survive. Restore data into an isolated target, reconcile Terraform ownership, recreate reviewed infrastructure, validate schema/object/index consistency and test draft → edit → approve → export. Only then plan cutover. A new cluster alone cannot restore missing database records.

## Before treating the recovered source as deployable

Recover extraction/retrieval/ingestion and the missing Terraform project roots. Replace static AI responses, remove hardcoded demo content, implement identity and tenant checks, reconcile all account/cluster names, review placeholder credentials and dependencies, verify HTTPS and network policy, add real readiness/dependency checks and rehearse backup restoration. Run full service integration and model evaluations in an authorized sandbox before any client promotion.

References: [AWS DR planning](https://docs.aws.amazon.com/wellarchitected/latest/reliability-pillar/plan-for-disaster-recovery-dr.html), [Terraform state locking](https://developer.hashicorp.com/terraform/language/state/locking), [Kubernetes probes](https://kubernetes.io/docs/concepts/workloads/pods/probes/), [GitHub Actions OIDC](https://docs.github.com/en/actions/concepts/security/openid-connect).
