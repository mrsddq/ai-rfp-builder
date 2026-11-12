# karpenter-nodepools

Renders Karpenter `karpenter.sh/v1` `NodePool` and `karpenter.k8s.aws/v1` `EC2NodeClass` custom
resources, one pair per entry in the `nodeClasses` / `nodePools` values maps.

## Why a Helm chart, not `kubernetes_manifest`

`kubernetes_manifest` performs a server-side dry-run at Terraform **plan** time, which means it
cannot plan against a cluster whose Karpenter CRDs do not exist yet — exactly the situation on the
first apply of a new cluster. `helm_release` does no such dry-run, so cluster creation, the
Karpenter controller install, and these node pools can all plan and apply in one run, ordered by
`depends_on`. The Karpenter chart ships its own CRDs under `crds/` and Helm applies `crds/` before
templates, so the CRDs exist by the time this chart's release runs. The Karpenter chart also has no
`extraObjects` key (as of 1.14.1), so a local chart is the only remaining option that keeps
plan-time independence from the CRDs.

This chart is rendered by `terraform/modules/eks-nodepools` via `helm_release` with computed
values. It is not installed by hand and is not referenced by any other project directly.

## CRD API versions targeted

- `karpenter.sh/v1` — `NodePool`
- `karpenter.k8s.aws/v1` — `EC2NodeClass`

Verified against Karpenter `1.14.1` (`appVersion` in `Chart.yaml`).

## Values schema

### `nodeClasses` (map, default `{}`)

Each key becomes the `EC2NodeClass` name. Fields per entry:

| Field | Type | Default | Notes |
|---|---|---|---|
| `role` | string | — | **Required.** Node IAM role **name**, not ARN. |
| `discoveryTagValue` | string | — | **Required.** Value matched against `karpenter.sh/discovery` on subnets and security groups. |
| `amiAlias` | string | `al2023@latest` | Karpenter derives the AMI family from the alias; do not also set `amiFamily`. |
| `rootVolume.deviceName` | string | `/dev/xvda` | |
| `rootVolume.volumeSize` | string | `100Gi` | Must be a quantity string, not a bare number. |
| `rootVolume.volumeType` | string | `gp3` | |
| `rootVolume.iops` | int | `3000` | |
| `rootVolume.throughput` | int | `125` | |
| `rootVolume.encrypted` | bool | `true` | Absent key defaults to `true`; an explicit `false` is honored (not rewritten by Sprig's `default`). |
| `rootVolume.deleteOnTermination` | bool | `true` | Same absent-vs-explicit-false handling as `encrypted`. |
| `httpPutResponseHopLimit` | int | `1` | Same absent-vs-explicit-zero handling. |
| `tags` | map | `{}` | Merged into `spec.tags`. A key here wins over the same key in `commonTags`. |

### `nodePools` (map, default `{}`)

Each key becomes the `NodePool` name. Fields per entry:

| Field | Type | Default | Notes |
|---|---|---|---|
| `nodeClass` | string | — | **Required.** Name of an `EC2NodeClass` (need not be defined in this same release). |
| `requirements` | list | — | **Required by the CRD.** The chart fails the template (rather than rendering `null`) if omitted. Passed through verbatim — this chart does not own archetype logic. |
| `weight` | int | — | Omitted from the manifest if unset. |
| `labels` | map | — | Applied to `template.metadata.labels`. |
| `annotations` | map | — | Applied to `template.metadata.annotations`. |
| `taints` | list | — | |
| `startupTaints` | list | — | |
| `expireAfter` | string | — | |
| `terminationGracePeriod` | string | — | |
| `limits` | map | — | |
| `consolidationPolicy` | string | `WhenEmptyOrUnderutilized` | |
| `consolidateAfter` | string | `0s` | **Always emitted**, even when unset — see below. |
| `budgets` | list | — | |

### `commonLabels` (map, default `{}`)

Merged into every rendered object's `metadata.labels`.

### `commonTags` (map, default `{}`)

Merged into every `EC2NodeClass` `spec.tags` as the estate-wide floor; a per-nodeclass `tags` entry
takes precedence over the same key here.

## Why `disruption.consolidateAfter` is always rendered

The `karpenter.sh/v1` CRD declares, for `spec.disruption`:

```yaml
disruption:
  default:
    consolidateAfter: 0s
  required:
    - consolidateAfter
```

Kubernetes structural-schema defaulting only applies an object-level `default` when the object is
**absent**. This template always emits `disruption:`, so the parent default never fires, and
`consolidateAfter` has no property-level default of its own. Omitting it here would be rejected by
the API server at install time with `spec.disruption.consolidateAfter: Required value`. `0s` is the
CRD's own default and is valid for `WhenEmptyOrUnderutilized` and `Balanced`; `WhenEmpty` requires a
non-zero value, so any pool using that policy must set `consolidateAfter` explicitly.

## Usage

Not installed by hand. `terraform/modules/eks-nodepools` invokes this chart via `helm_release` with
values computed from its own archetype defaults. `values/dev.yaml` in this chart is a `helm lint` /
`helm template` fixture only — it is not deployment input.

```bash
helm lint . --values values/dev.yaml
helm template np . --values values/dev.yaml
```
