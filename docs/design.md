# Platform Design

## Overview

`k8s-ephemeral-test-envs` provisions a disposable, OAuth2/OIDC-protected test environment for every pull request in the workload repository. Each environment is created on demand, verified by automated tests, and destroyed when the pull request closes.

The platform targets a single-node k3s cluster on a resource-constrained host (4 GB RAM), so it shares one Keycloak instance across environments and caps the number of concurrent environments.

## Repositories

| Repository | Role | Owns |
|---|---|---|
| `oauth2-oidc-demo` | Workload under test | application code, app tests, image build and publish to GHCR, app CI |
| `k8s-ephemeral-test-envs` (this repository) | Environment platform | host bootstrap, k3s, shared Keycloak, Crossplane, provisioning API, deploy/destroy workflows, platform tests |

**Contract:** the workload repository publishes `ghcr.io/arpann2/oauth2-oidc-demo:<tag>`. The platform deploys any `image_tag` it is given and never builds application code. See [ADR-0001](adr/0001-two-repository-split.md).

## Components

- **GitHub Actions (hosted runners):** build and publish workload images; run platform-level checks.
- **Self-hosted runner:** runs on the cluster host and applies/deletes resources in the cluster. Restricted to trusted workflows.
- **k3s cluster:** single-node Kubernetes with the bundled Traefik ingress controller.
- **Shared Keycloak:** one instance in the `keycloak` namespace, realm `ephemeral`. Running a Keycloak instance per environment would exceed the host's memory budget. A `crossplane-admin` service client with realm-admin rights lets Crossplane manage per-environment clients.
- **Crossplane + Keycloak provider:** installed in `crossplane-system`. Reconciles an `EphemeralEnvironment` custom resource into a namespace, a Keycloak client with a generated connection secret, a Deployment, a Service and an Ingress.

## Environment model

- **Identity:** the pull request number, `pr-<n>`.
- **Naming:** namespace `env-pr-<n>`, Keycloak client `workload-pr-<n>`, image tag `pr-<n>-<sha>`.
- **Updates:** a new commit on the same pull request updates the environment in place (idempotent apply); it never creates a duplicate.
- **Concurrency:** at most two environments on the current host; workflow runs are serialized with an Actions `concurrency` group.
- **Redirect URIs:** exact per-environment URL, never wildcards.
- **Teardown:** deleting the environment resource removes every child resource, including the Keycloak client. Zero orphans.
- **Host naming:** wildcard DNS via nip.io — Keycloak at `keycloak.<host-ip>.nip.io`, each environment at `pr-<n>.<host-ip>.nip.io`. Exact redirect URI per environment: `http://pr-<n>.<host-ip>.nip.io/login/oauth2/code/keycloak`. See [ADR-0002](adr/0002-nip-io-ingress-hosts.md).

## Provisioning flow

### Manual harness (Phase 5a)

1. Operator triggers `deploy-ephemeral.yaml` with `env_name` and `image_tag`.
2. The self-hosted runner applies an `EphemeralEnvironment` resource to the cluster.
3. Crossplane creates the namespace, Keycloak client, Deployment, Service and Ingress.
4. Platform tests verify the environment before the run is marked successful.
5. `destroy-ephemeral.yaml` deletes the resource; Crossplane removes all child resources.

### Pull-request automation (Phase 5b)

1. A pull request event (`opened`, `reopened`, `synchronize`) fires in the workload repository.
2. Workload CI builds and pushes image `pr-<n>-<sha>` to GHCR.
3. The workload workflow sends a cross-repository `repository_dispatch` to the platform repository with the pull request number, image tag and action.
4. The platform workflow applies (or updates) the `EphemeralEnvironment` resource on the self-hosted runner.
5. Crossplane reconciles the environment; the OIDC end-to-end test gates success.
6. On `closed`, the workload workflow dispatches a destroy action; the platform deletes the resource and verifies teardown.

Pull requests from forks are skipped: they receive no secrets and the self-hosted runner never executes untrusted code.

## Workload runtime

The workload receives its Keycloak settings from environment variables (`OAUTH2_ISSUER_URI`, `OAUTH2_CLIENT_ID`, `OAUTH2_CLIENT_SECRET`), with the client credentials injected from the Crossplane-generated Kubernetes Secret. Each environment pod sets resource requests/limits and JVM memory caps sized for the host budget.

## Security

- No secrets are committed. Local values live in `.env` (gitignored); only placeholders are committed in `.env.example`.
- Cluster credentials and cross-repository tokens are stored as GitHub Actions secrets and Kubernetes Secrets.
- Workflow inputs are validated (`^[a-z0-9-]+$`) and passed through `env:`; they are never interpolated directly into shell commands.
- The self-hosted runner is limited to `workflow_dispatch` and same-repository branches; fork pull requests are never executed on it.
- The cross-repository token is a fine-grained PAT scoped to the platform repository only.
- Redirect URIs are exact per environment; wildcard redirect URIs are rejected by policy checks.

## Resource budget

| Layer | Estimate | Lifecycle |
|---|---|---|
| Host OS | ~400 MB | Permanent |
| k3s control plane | ~500 MB | Permanent |
| Crossplane + Keycloak provider | ~400 MB | Permanent |
| Shared Keycloak | ~900 MB | Permanent |
| Each ephemeral environment | 256–512 MB | Temporary (max 2) |
| Swap file | 2 GB (active); 4 GB if needed | Buffer for JVM startup spikes |

Estimates are replaced with measured values during Phase 2; the concurrency cap is adjusted if needed.

## Open decisions

- Measured memory usage and final concurrent-environment cap (Phase 2).
- Cross-repository dispatch token details (Phase 5).
