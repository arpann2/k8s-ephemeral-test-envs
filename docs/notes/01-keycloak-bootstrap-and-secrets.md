# Keycloak bootstrap, Kubernetes secrets and GitOps

`platform/keycloak/deploy.sh` deploys the shared Keycloak instance. It is a bash script rather than plain `kubectl apply -f`, and it is the reason GitOps (Flux/Argo) is not used for this step yet. This note explains the mechanism and the alternatives.

## What `deploy.sh` does

1. **Validates `HOST_IP`** — must be an IPv4 address, because it is embedded in nip.io hostnames.
2. **Applies the namespace** (`kubectl apply -f namespace.yaml`).
3. **Creates the credentials Secret once.** On first run it generates random values with `openssl rand -hex 24` and creates the `keycloak-credentials` Secret in the `keycloak` namespace. On later runs it reads the existing client secret from that Secret instead of regenerating it.
4. **Renders the realm import.** `realm/ephemeral-realm.json` contains `${CROSSPLANE_ADMIN_CLIENT_SECRET}` as a placeholder for the `crossplane-admin` client secret. The script replaces it with the value from step 3 in a temporary file and creates/updates the `keycloak-realm-import` ConfigMap from that rendered file. The temp file is removed by a `trap` on exit.
5. **Renders and applies the manifests.** It replaces `${HOST_IP}` in `pvc.yaml`, `deployment.yaml`, `service.yaml` and `ingress.yaml`, then applies each one.
6. **Waits for rollout** (`kubectl rollout status deployment/keycloak --timeout=240s`) and prints the URLs and the commands to read credentials.

On startup, Keycloak runs with `--import-realm`, reads `/opt/keycloak/data/import/ephemeral-realm.json` from the ConfigMap, and creates the `ephemeral` realm, the `crossplane-admin` client with that exact secret, and its service-account roles.

## Why a script instead of plain `kubectl apply`?

Plain `kubectl apply -f` expects static YAML where every value is already known. Four things here cannot be static in a public repository:

| Need | Why plain YAML cannot do it |
|---|---|
| Generate random secrets | YAML has no `openssl rand`. Hardcoding a password in git is unacceptable; generating it manually with `kubectl create secret` still has to be kept in sync with the realm JSON. |
| Keep two places consistent | The client secret must be identical in the Keycloak realm import JSON **and** in the Kubernetes Secret that Crossplane will later use. A script generates/reads one value and injects it into both. |
| Idempotent reruns | Rerunning the script reuses the existing Secret rather than rotating it and breaking logins. YAML cannot express "create only if missing". |
| Keep the LAN IP out of git | `${HOST_IP}` is private; the script substitutes it at deploy time, so the repository only contains a placeholder. |

Alternatives exist — Helm (templating plus functions), Kustomize (overlays, but no random generation), `envsubst` (substitution only) — but for five files a short, readable script needs no extra tooling beyond `kubectl` and `openssl`.

## How secrets flow at deploy time

- **Secret (`keycloak-credentials`)** holds `admin-username`, `admin-password` and `crossplane-admin-client-secret`. It is stored in the cluster's etcd as base64-encoded data. Base64 is encoding, **not encryption**; access is controlled by RBAC. `deployment.yaml` injects the admin credentials with `secretKeyRef`, so the Deployment never contains the password.
- **ConfigMap (`keycloak-realm-import`)** holds the rendered `ephemeral-realm.json`, including the `crossplane-admin` client secret. ConfigMaps are intended for non-secret config, so this object effectively carries a secret too. That is acceptable for a demo but is a smell to revisit (mount the file from a Secret, or let a Keycloak operator manage clients and credentials).

"In-cluster" means the generated values exist only in the cluster's API server/etcd, created by `deploy.sh`; they are never written to the repository or persisted on disk.

## Why GitOps cannot reproduce `deploy.sh`

Flux and Argo CD are declarative reconcilers: they take files from Git and make the cluster match them. They do not:

- run `openssl rand` to create a new password,
- `sed` that password into another file,
- reuse an already-existing Secret on subsequent syncs.

Committing the rendered realm JSON with the real secret would publish it. Committing the placeholder would make Keycloak import the literal string `${CROSSPLANE_ADMIN_CLIENT_SECRET}` as the client secret. (Flux can substitute values from cluster Secrets into manifests during sync via `postBuild.substituteFrom`, but something still has to create those Secrets.)

To manage Keycloak through GitOps, a secret-management layer is needed.

## Secret-management layers

The problem: GitOps wants everything in Git, but secrets must never be in Git in plaintext. Three common answers:

### SOPS

SOPS encrypts **values inside a YAML/JSON file**, so the ciphertext file can be committed to Git.

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: keycloak-credentials
stringData:
  admin-password: ENC[AES256_GCM,data:...,iv:...,tag:...]
```

- Encrypt locally with `sops -e` using an age key or a cloud KMS.
- The decryption key is stored as a Kubernetes Secret in the cluster (or in CI).
- Flux decrypts SOPS-encrypted files natively; Argo CD needs a plugin (such as ksops).
- Good for secrets prepared ahead of time and committed alongside manifests.

### Sealed Secrets (Bitnami)

A controller in the cluster holds a private key. The `kubeseal` CLI encrypts a normal Secret into a `SealedSecret` resource that only that cluster can decrypt; the controller creates the real Secret.

```bash
kubectl create secret generic keycloak-credentials ... --dry-run=client -o yaml \
  | kubeseal --format yaml > sealedsecret.yaml
```

- Safe to commit; scoped by namespace and name; re-encryptable for another cluster with the controller's public certificate.
- The controller's private key must be backed up.
- Good for single-cluster GitOps setups.

### External Secrets Operator (ESO)

Secrets live in an external store (HashiCorp Vault, cloud secret managers, 1Password, Infisical, and so on). A committed `ExternalSecret` references a key in that store; ESO creates and rotates the Kubernetes Secret.

```yaml
kind: ExternalSecret
spec:
  secretStoreRef: { name: vault }
  target: { name: keycloak-credentials }
  data:
    - secretKey: admin-password
      remoteRef: { key: platform/keycloak, property: admin-password }
```

- Best for production, multiple clusters and automated rotation; it requires running/connecting to an external store, which is heavy for one 4 GB host.

| Tool | Secret lives in | In Git? | Complexity | Good for |
|---|---|---|---|---|
| SOPS | encrypted in Git | yes (ciphertext) | low | static secrets + Flux |
| Sealed Secrets | encrypted in Git | yes (`SealedSecret`) | low–medium | single-cluster GitOps |
| ESO | external store | only a reference | medium–high | multi-cluster / rotation |

## Decision for this project

- Keep `deploy.sh` as the Keycloak bootstrap. It is transparent, keeps secrets and the private host IP out of git, and requires no extra components.
- Crossplane uses the `crossplane-admin` client from the `keycloak-credentials` Secret to manage per-environment clients in Phase 3/4; no secrets are committed.
- GitOps is deferred (see [GitOps note](02-gitops-argocd-vs-flux.md)). If Flux is later adopted for the shared platform layer, choose SOPS or Sealed Secrets for the long-lived secrets and remove the ConfigMap-secret smell (for example, seal the realm import or move to a Keycloak operator).
- The decision is recorded in [ADR-0003](../adr/0003-keycloak-bootstrap-and-secrets.md).
