# Bootstrap shared Keycloak with a script; defer GitOps

The shared Keycloak instance is deployed by `platform/keycloak/deploy.sh`, a bash wrapper around `kubectl`. It generates the admin password and `crossplane-admin` client secret in-cluster on first run, renders the realm import JSON and manifests with those values and the host address, and applies them idempotently.

GitOps controllers (Flux, Argo CD) are declarative reconcilers and cannot run this generation/rendering logic. Managing Keycloak through GitOps would require a secret-management layer (SOPS, Sealed Secrets or External Secrets) or a Keycloak operator, plus a decision on how ephemeral environments are triggered. That is deferred until after the core per-PR lifecycle and RAM budget are proven.

## Status

accepted

## Considered Options

- **Plain `kubectl apply` of static YAML** — would require committing secrets or manually keeping the Keycloak client secret in sync between the realm JSON and a Kubernetes Secret, and committing the private host IP.
- **Helm/Kustomize templating** — can render placeholders, but still cannot generate and reuse random secrets without extra mechanisms; adds tooling for five files.
- **GitOps from the start** — adds Flux/Argo footprint on a 4 GB host, duplicates Crossplane's reconciliation role for environments, and still needs a secret-management layer for Keycloak bootstrap.

## Consequences

- Secrets are generated in-cluster and never committed; the host IP is substituted at deploy time from `HOST_IP`.
- The realm import ConfigMap contains the rendered client secret and is readable within the `keycloak` namespace; acceptable for this demo and to be revisited if GitOps or a Keycloak operator is adopted.
- Deploying Keycloak requires running the script from a machine with `kubectl` access, not a plain `kubectl apply -f`.
- GitOps and secret management (SOPS, Sealed Secrets, External Secrets) remain stretch options for the shared platform layer.

See [Keycloak bootstrap, Kubernetes secrets and GitOps](../notes/01-keycloak-bootstrap-and-secrets.md) and [GitOps: Argo CD vs Flux CD](../notes/02-gitops-argocd-vs-flux.md) for the detailed reasoning.
