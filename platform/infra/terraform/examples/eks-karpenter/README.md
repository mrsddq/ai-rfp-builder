# eks-karpenter reference example

**This is a reference, never a deployable root.** It wires three modules together —
[`eks-cluster`](../../modules/eks-cluster), [`eks-karpenter`](../../modules/eks-karpenter) and
[`eks-nodepools`](../../modules/eks-nodepools) — to demonstrate correct usage of all three. There is
**no backend block** anywhere in this directory (`versions.tf`), which makes it structurally
impossible to `terraform apply` against shared state.

**`terraform/projects/base-infra` (RFPB-206) is the real, deployable consumer.** Its module calls
must match the authoritative interface recorded in the RFPB-205 plan, section 8.1. If this example
and that section ever disagree, section 8.1 wins.

This project owns no resources directly: `main.tf` is three `module` blocks and nothing else.

## Endpoint topology: why public+private, not private-only

`endpoint_public_access = true` and `endpoint_private_access = true` in `vars/example.tfvars`, with
a `/32` allow-list, is the **only topology reachable in this account today**. This same root installs
two `helm_release` resources (Karpenter itself, via `eks-karpenter`, and the node pool CRs, via
`eks-nodepools`), and with no public endpoint there is nothing in the account that can reach the API
server to install them — no bastion, no VPN, and the `ssm`/`ssmmessages`/`ec2messages`/`eks-auth`
interface endpoints are all absent (spec section 6.3).

`eks-cluster` fully supports the private-only topology (N4). `vars/example.tfvars` carries the
private-only block commented out, directly below the active one, so it is one uncomment away once
its three prerequisites land (RFPB-205 plan section 1.4):

1. A dedicated interface-endpoint security group from `projects/network`, wired into
   `eks-cluster`'s `vpc_endpoint_security_group_ids` input.
2. The `ssm` / `ssmmessages` / `ec2messages` / `eks-auth` interface endpoints.
3. A bastion, or some other SSM-reachable path to the API server, since there is nothing else in
   this account that can reach a private-only endpoint.

Switching topologies also needs `isolated_vpc = true` on `eks_karpenter` — without it the controller
keeps reaching for the public pricing endpoint and logs pricing-refresh failures indefinitely.

## `permissions_boundary_arn` is effectively mandatory

It is typed as an optional string (default `null`) in both `eks-cluster` and `eks-karpenter`, so
the modules themselves stay usable by a caller with no boundary at all. In this estate that is not
merely less safe: the execution role RFPB-204 provisions denies `iam:CreateRole` without a matching
boundary, so an apply with `permissions_boundary_arn = null` fails **after the cluster already
exists** rather than at the first plan. Always set it.

## Two-stage first apply

The `helm` provider's `kubernetes.host` / `kubernetes.cluster_ca_certificate` (`providers.tf`) come
from `local.cluster_endpoint` / `local.cluster_ca`, which in turn read `module.eks_cluster`'s
outputs. On a brand-new cluster those outputs do not exist until `eks_cluster` has already applied,
so a first-ever `terraform apply` against a real backend needs two passes: one that creates the
cluster (`-target=module.eks_cluster` or simply letting the first apply fail past that point and
re-running), then a second, unrestricted apply that installs Karpenter and the node pools. This
example never applies — see "What is verified, and how" below — so it never needs the second pass;
`projects/base-infra` (RFPB-206) is where this caveat actually bites.

## Pointing this at an existing cluster

Set `create_cluster = false` and fill in `cluster_access`:

```hcl
create_cluster = false

cluster_access = {
  cluster_name = "my-existing-cluster"
  endpoint     = "https://ABCDEF0123456789.gr7.ap-south-1.eks.amazonaws.com"
  ca_cert      = "<base64 CA data>"
  # role_arn / profile optional — only needed if the calling identity needs to assume a role or
  # switch AWS CLI profile to run `aws eks get-token`.
}
```

`eks_karpenter` and `eks_nodepools` never reference `module.eks_cluster` directly — `main.tf` passes
`local.cluster_name` / `local.cluster_endpoint` / `module.eks_karpenter.node_iam_role_name`, all
plain strings. That is what N1 ("standalone and portable") and N2 ("installable on a cluster it did
not create") mean concretely: nothing in `main.tf` changes between the two topologies, only
`locals.tf`'s fallback resolves differently. `vars/example-minimal.tfvars` exercises exactly this
path with every `create_*` flag off.

## What is verified, and how

A real `terraform plan` needs AWS credentials and a backend; neither exists here, and RFPB-206 owns
the project that plans for real. What this directory can prove **without** either:

```bash
cd terraform/examples/eks-karpenter
terraform init -backend=false
terraform validate
terraform fmt -check -recursive .
```

`terraform validate` does **not** evaluate `-var-file` at all, so it never reaches any `variable
validation` block — not this root's, not the child modules'. The tool that does is `terraform
console`, which:

- **Works in this directory** because there is no backend block to initialize (`init -backend=false`
  is enough — no `backend_override.tf` workaround needed here; that recipe is for RFPB-206's
  `projects/base-infra`, which does declare `backend "s3" {}`).
- **Exits `0` even when a validation fails.** It prints the `Error:` block, then a `Warning:`, then
  the value, then exits `0`. Every gate below therefore captures stderr to a file and asserts on the
  presence or absence of the literal string `Error:` — never on the exit status, and never by piping
  a live console stream straight into `grep` under this machine's zsh (see plan section 1.2.1, items
  1 and 5, for why both matter).

Paste this helper into the shell first:

```bash
tf_console() { # usage: tf_console <expect-ok|expect-error> <var-file> <expression>
  local mode=$1 vf=$2 expr=$3 err
  err=$(mktemp)
  printf '%s\n' "$expr" | terraform console -var-file="$vf" >/dev/null 2>"$err"
  if grep -q 'Error:' "$err"; then
    [ "$mode" = expect-error ] && echo "OK   (expected error) $expr" || { echo "FAIL $expr"; sed 's/\x1b\[[0-9;]*m//g' "$err"; return 1; }
  else
    [ "$mode" = expect-ok ]    && echo "OK   $expr"                  || { echo "FAIL: expected an error and got none: $expr"; return 1; }
  fi
}
```

Positive cases — both var files must produce no `Error:` at all. The `module.*` expressions are what
force the child modules' variables to bind, which is what evaluates their validations:

```bash
tf_console expect-ok vars/example.tfvars         'local.tags'
tf_console expect-ok vars/example.tfvars         'module.eks_nodepools.nodepool_names'
tf_console expect-ok vars/example.tfvars         'module.eks_cluster.discovery_tag_value'
tf_console expect-ok vars/example-minimal.tfvars 'local.tags'
tf_console expect-ok vars/example-minimal.tfvars 'module.eks_nodepools.nodepool_names'
```

Negative case — the archetype enum must fire on `vars/bad-archetype.tfvars`:

```bash
tf_console expect-error vars/bad-archetype.tfvars 'module.eks_nodepools.nodepool_names'
```

The remaining negative cases need a one-off `-var` override rather than a var file, so they call
`terraform console` directly and grep **their own** error message — grepping the generic `Error:`
would let one validation firing mask another that did not:

```bash
# The 0.0.0.0/0 rejection on the API allow-list — must fail.
printf 'local.tags\n' | terraform console -var-file=vars/example.tfvars \
  -var='endpoint_public_access_cidrs=["0.0.0.0/0"]' >/tmp/neg.out 2>/tmp/neg.err
grep -q '0.0.0.0/0' /tmp/neg.err \
  && echo "OK: open-CIDR rejection fires" || { echo "FAIL: 0.0.0.0/0 accepted"; exit 1; }

# Public access on with an empty allow-list — must fail.
printf 'local.tags\n' | terraform console -var-file=vars/example.tfvars \
  -var='endpoint_public_access_cidrs=[]' >/tmp/neg.out 2>/tmp/neg.err
grep -q 'endpoint_public_access_cidrs' /tmp/neg.err \
  && echo "OK: empty allow-list rejection fires" || { echo "FAIL: public endpoint with no allow-list accepted"; exit 1; }

# Neither endpoint enabled — must fail.
printf 'local.tags\n' | terraform console -var-file=vars/example.tfvars \
  -var='endpoint_public_access=false' -var='endpoint_private_access=false' >/tmp/neg.out 2>/tmp/neg.err
grep -q 'at least one of endpoint_public_access' /tmp/neg.err \
  && echo "OK: endpoint cross-validation fires" || { echo "FAIL: both-false accepted"; exit 1; }

# Discovery tagging requested with no node SG to tag — must fail.
printf 'local.tags\n' | terraform console -var-file=vars/example.tfvars \
  -var='create_node_security_group=false' >/tmp/neg.out 2>/tmp/neg.err
grep -q 'tag_node_security_group_for_discovery requires' /tmp/neg.err \
  && echo "OK: node-SG cross-validation fires" || { echo "FAIL: untaggable combination accepted"; exit 1; }
```

Finally, the module's GPU-off-by-default claim on its own output — the three GPU pools in
`vars/example.tfvars` omit `enabled` entirely and must not render. This is where the wired example
root diverges from a leaf-module gate: `rendered_values.nodeClasses[*].role` is
`var.node_iam_role_name`, wired here to `module.eks_karpenter.node_iam_role_name` — a real
`aws_iam_role` attribute, not the literal string a leaf-module test would pass. `terraform console`
has no state and performs no plan, so **any module output that resolves through a managed resource
attribute prints `(known after apply)`, unconditionally** — this held true in testing even with
`create_karpenter = false` (count = 0) and even after forcing `cluster_name` to a known literal via
`-var`, so it is not something a `-var` override on this root can work around. `jsonencode()` of the
whole `rendered_values` map therefore never produces JSON here, only the literal string
`(known after apply)`. The fix is to query `nodePools` and `nodeClasses[*].rootVolume` separately —
neither touches `role` — which keeps every value in the query fully known:

```bash
printf 'jsonencode(module.eks_nodepools.rendered_values.nodePools)\n' \
  | terraform console -var-file=vars/example.tfvars >/tmp/rv_pools.json 2>/tmp/rv_pools.err
printf 'jsonencode({for k, v in module.eks_nodepools.rendered_values.nodeClasses : k => v.rootVolume})\n' \
  | terraform console -var-file=vars/example.tfvars >/tmp/rv_rv.json 2>/tmp/rv_rv.err
grep -q 'Error:' /tmp/rv_pools.err /tmp/rv_rv.err \
  && { echo "FAIL: console error"; sed 's/\x1b\[[0-9;]*m//g' /tmp/rv_pools.err /tmp/rv_rv.err; exit 1; }
tr -d '\n' < /tmp/rv_pools.json > /tmp/rv_pools.clean.json
tr -d '\n' < /tmp/rv_rv.json   > /tmp/rv_rv.clean.json
python3 - <<'PY'
import json
pools    = json.loads(json.loads(open('/tmp/rv_pools.clean.json').read().strip()))
rootvols = json.loads(json.loads(open('/tmp/rv_rv.clean.json').read().strip()))

assert set(pools) == {'general', 'memory'}, sorted(pools)
for name, p in pools.items():
    assert p.get('consolidateAfter'), f'{name} has no consolidateAfter'
    keys = [r['key'] for r in p['requirements']]
    assert 'topology.kubernetes.io/zone' not in keys, f'{name} is AZ-pinned'
for name, rv in rootvols.items():
    assert rv['encrypted'] is True, rv
    assert isinstance(rv['volume_size'], str), 'volume_size must be a quantity string'
print('OK: example.tfvars renders', len(pools), 'pools, GPU pools correctly absent')
PY
```

Repo-wide check, since this adds files under `terraform/`:

```bash
cd "$(git rev-parse --show-toplevel)" && make lint
```

Passing looks like: `Success! The configuration is valid.` from `validate`, no output from `fmt
-check`, `OK` on every positive and negative case above, `OK (expected error)` on the archetype
gate, and the `rendered_values` block printing its own `OK` line.
