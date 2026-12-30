# GitOps on this platform: Argo CD vs Flux CD

Both Argo CD and Flux CD are CNCF-graduated GitOps tools: they reconcile the cluster toward desired state stored in Git, polling for changes (or reacting to webhooks) and correcting drift. This note records why neither is used yet, how each would fit, and what the trade-offs are on a 4 GB single-node k3s host.

## What GitOps solves — and what it does not

Polling `main` and auto-syncing is a good fit for **long-lived** resources: platform configuration, controllers, shared Keycloak, Crossplane installs.

It does **not** replace the lifecycle of **ephemeral per-PR environments**:

- A PR opening/updating needs a new image tag (`pr-<n>-<sha>`) and an environment created or updated.
- A PR closing must remove the environment and its Keycloak client.
- Polling `main` knows nothing about PR events. CI is still required — GitHub Actions applying/deleting the `EphemeralEnvironment` CR, with concurrency still capped at two. Alternatively Argo CD's ApplicationSet pull-request generator can create an Application per PR, but that typically means CI committing per-PR manifests to git, with write-back commits, race conditions and cleanup of stale state.

The platform already has a reconciler for per-environment resources: **Crossplane**. GitOps only works well if ownership is explicit:

| Owner | Resources |
|---|---|
| GitOps (Flux/Argo) | Long-lived platform desired state: namespaces, Keycloak, Crossplane install, providers, XRD/Composition |
| Crossplane | Ephemeral environment children: namespace, Keycloak client, Deployment, Service, Ingress |
| CI workflow | Lifecycle trigger: create/update/destroy the `EphemeralEnvironment` CR |

If GitOps and CI both apply the same manifests, they fight each other.

## Resource cost on the 4 GB host

Approximate idle memory figures from community measurements; exact numbers vary by version and configuration and must be measured on the actual host (Phase 2.5):

| Tool | Components | Approximate idle RAM |
|---|---|---|
| Flux CD | source, kustomize, helm (plus optional notification/image controllers) | ~200–350 MB (~200 MB with image controllers off) |
| Argo CD | server, repo-server, application-controller, Redis, Dex, ApplicationSet | ~600 MB–1 GB |

Rough host budget: host OS + k3s ~1.1 GB, Keycloak ~0.9 GB, Crossplane + provider ~0.4 GB, two Spring Boot environments ~0.5–1 GB, plus 2 GiB swap. Flux is tight but plausible; Argo CD would likely push JVM workloads into swap.

## Argo CD vs Flux CD for this project

- **Flux CD** — modular controllers, CLI/`kubectl`-native, no first-party UI, lighter footprint. Declarative `GitRepository` + `Kustomization`/`HelmRelease` fits managing `platform/` manifests from `main`. It has native SOPS decryption and an image-automation controller. Best fit if GitOps is added on this hardware.
- **Argo CD** — richer web UI, RBAC/projects, ApplicationSet, SSO (which could use the platform's own Keycloak). Heavier footprint and one more public surface to harden. Justified only if the UI/SSO visibility is a specific goal and the RAM budget allows it.

Do not run both; they solve the same problem.

## Another snag: Keycloak bootstrap

`platform/keycloak/deploy.sh` generates secrets in-cluster and renders the realm ConfigMap with them (see [Keycloak bootstrap note](01-keycloak-bootstrap-and-secrets.md)). A GitOps controller applying files from Git cannot run that generation logic, so adopting GitOps for Keycloak also requires a secret-management layer (SOPS, Sealed Secrets or External Secrets) or moving to a Keycloak operator.

## Decision for this project

- **Do not add GitOps now.** Finish Phase 2.5 (RAM measurement), Phase 3 (Crossplane + manual environment) and Phase 5 (CI-driven lifecycle) first with the push-based model. Those are the core of the project.
- **Revisit after Phase 5 and the RAM measurement.** If adopted:
  - Prefer **Flux CD** for the shared platform layer only, keeping ephemeral `EphemeralEnvironment` lifecycle in CI + Crossplane.
  - Choose Argo CD only if its UI/SSO is worth the extra memory, and adjust concurrency or swap if needed.
  - Add a secret-management layer for Keycloak credentials before managing Keycloak from Git.
  - Record the final choice in an ADR.
- The current evaluation is reflected in the roadmap's stretch section.
