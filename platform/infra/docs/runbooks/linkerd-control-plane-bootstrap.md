# Linkerd control-plane bootstrap (cert-manager mTLS)

Covers the two failures that kept the dev1 Linkerd control-plane in
`CrashLoopBackOff` / `Init:0/1` and how the terraform config in
`terraform/projects/platform/service-mesh.tf` was fixed. Both fixes are required
together for the control-plane to come up when the identity issuer is backed by
cert-manager (`identity.externalCA=true`).

## Symptoms

```
linkerd-destination      0/4  CrashLoopBackOff   (destination/policy/sp-validator crash, linkerd-proxy CreateContainerConfigError)
linkerd-identity         0/2  Init:0/1
linkerd-proxy-injector   0/2  Init:0/1
```

`helm list -n linkerd` shows `linkerd-control-plane` as `failed`
("context deadline exceeded") because `wait=true` times out waiting for pods
that never become ready.

## Cause 1 — missing `linkerd-identity-trust-roots` ConfigMap

Every injected proxy reads `LINKERD2_PROXY_IDENTITY_TRUST_ANCHORS` from a
`configMapKeyRef` on `linkerd-identity-trust-roots` (key `ca-bundle.crt`) and
mounts it as the `trust-roots` volume. When the chart is installed with
`identity.externalCA=true`, the `linkerd-control-plane` chart (1.16.11 /
stable-2.14.10) does **not** emit that ConfigMap — it treats the trust roots as
externally provisioned and only references them. Nothing in `service-mesh.tf`
created it, so the proxies failed with:

```
Error: configmap "linkerd-identity-trust-roots" not found   -> CreateContainerConfigError
```

Verified with `helm template` of the same chart/values: with `externalCA=true`
only `linkerd-config` is rendered as a ConfigMap; without the flag the chart
also renders `linkerd-identity-trust-roots` (data key `ca-bundle.crt`).

**Fix:** create the ConfigMap in terraform, keyed off the same trust-anchor
secret that feeds `identityTrustAnchorsPEM`, ordered before the helm release via
`depends_on`. See `kubernetes_config_map.linkerd_identity_trust_roots`.

## Cause 2 — RSA issuer where Linkerd requires ECDSA P-256

With the ConfigMap in place the proxies started but the identity controller
rejected every certificate signing request:

```
x509: requested SignatureAlgorithm does not match private key type
```

Linkerd proxies present ECDSA P-256 CSRs, but the cert-manager `Certificate`
resources did not set `spec.privateKey`, so cert-manager defaulted to RSA 2048.
The identity issuer could not sign the ECDSA CSRs, no proxy obtained identity,
the meshed liveness probe on `:9990` timed out, and kubelet restarted the
control-plane pods in a loop.

**Fix:** set `privateKey = { algorithm = "ECDSA", size = 256, rotationPolicy = "Always" }`
on both the root trust-anchor Certificate (`linkerd_root_ca`) and the identity
issuer Certificate (`linkerd_identity_issuer_cert`). The trust-roots ConfigMap
and `identityTrustAnchorsPEM` both derive from the trust-anchor secret, so they
pick up the new ECDSA root automatically.

## Applying / recovering

A `failed` release with no deployed revision cannot be upgraded
(`helm upgrade` errors "has no deployed releases"). To recover cleanly:

```bash
helm uninstall linkerd-control-plane -n linkerd
# force ECDSA re-issuance so the data source reads the new material:
kubectl delete secret linkerd-identity-issuer linkerd-identity-trust-anchor -n linkerd
make tf-apply PROJECT=platform ENV=dev1
```

Note: `data.kubernetes_secret.linkerd_trust_anchor` is read at plan time. After
changing the key algorithm, plan once so cert-manager has reissued the secret as
ECDSA, then apply — otherwise the release installs against the stale RSA anchor.

## Verify

```bash
kubectl get pods -n linkerd          # destination 4/4, identity 2/2, proxy-injector 2/2, Running
kubectl get cm -n linkerd linkerd-identity-trust-roots
helm status linkerd-control-plane -n linkerd   # deployed
kubectl get secret -n linkerd linkerd-identity-trust-anchor -o jsonpath='{.data.tls\.crt}' \
  | base64 -d | openssl x509 -noout -text | grep 'Public Key Algorithm'   # id-ecPublicKey
```
