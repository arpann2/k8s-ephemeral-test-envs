# Roadmap — `k8s-ephemeral-test-envs`

> Self-service ephemeral test environments on Kubernetes (k3s) with Crossplane, Keycloak and GitHub Actions.

The point of this project is **one disposable test environment per pull request**: created when a PR opens or is updated, verified by automated tests, and destroyed when the PR closes.

Each phase ends with something **demoable**, and each feature has acceptance criteria so "done" is testable. Phases are ordered so every step produces a working system; nothing depends on a later phase.

**Current state:** platform repository is on GitHub (Phase 0 nearly complete — topics pending). Workload repository publishes images to GHCR via CI. k3s is running on the host; host bootstrap notes, ADR-0002 and the shared Keycloak manifests are committed, ready to deploy. Crossplane is not installed yet.

**Legend:** `[ ]` todo · `[~]` in progress · `[x]` done

---

## Repo boundaries

| Repository | Role | Owns |
|---|---|---|
| **Workload repo** — `oauth2-oidc-demo` | Workload under test | app code, app tests, image build and publish to GHCR, app CI |
| **Platform repo** — `k8s-ephemeral-test-envs` (this repo) | Environment platform | host bootstrap, k3s, shared Keycloak, Crossplane, XRD + Composition, deploy/destroy workflows, platform tests, platform docs |

**Contract between them:** the workload repo publishes `ghcr.io/arpann2/oauth2-oidc-demo:<tag>`; this repo deploys any `image_tag` it is given and never builds app code.

## Environment model

- **Identity:** the pull request number — `pr-<n>`.
- **Naming:** namespace `env-pr-<n>`, environment client `workload-pr-<n>`, image tag `pr-<n>-<sha>`.
- **Updates:** a new commit on the same PR updates the environment in place (idempotent apply), never duplicates it.
- **Concurrency:** at most **2** environments on the 4 GB host; workflow runs serialized with an Actions `concurrency` group.
- **Teardown:** closing the PR destroys the environment and its external resources; zero orphans.
- **Fork PRs:** skipped — no secrets are available to them, and the self-hosted runner never executes untrusted code.
- **Host naming:** `pr-<n>.<host-ip>.nip.io` via nip.io wildcard DNS; exact redirect URI `http://pr-<n>.<host-ip>.nip.io/login/oauth2/code/keycloak`. See ADR-0002.

---

## Progress at a glance

| Phase | Outcome | Status |
|---|---|---|
| 0. Platform repo foundation | Clean public repo with clear documentation | `[~]` |
| 1. Workload image pipeline | App published to GHCR, CI green | `[~]` |
| 2. k3s + shared Keycloak | Cluster layer and shared identity provider | `[~]` |
| 3. Crossplane + manual env | One env created and destroyed by hand | `[ ]` |
| 4. Self-service API | One custom resource = one environment | `[ ]` |
| 5. CI/CD orchestration | Manual harness, then automatic per-PR envs | `[ ]` |
| 6. Platform test gates | Broken or leaking envs fail the pipeline | `[ ]` |
| 7. Documentation & release polish | Clear docs and reproducible onboarding | `[ ]` |

---

## Phase 0 — Platform repo foundation

*Goal: clean, well-documented repository with no committed secrets or irrelevant details.*

- [x] **0.1 Create repository `k8s-ephemeral-test-envs`** — GitHub repository created and `main` pushed; local and remote are in sync.
  - *Accept:* remote exists on GitHub and `main` is pushed.
- [~] **0.2 Set GitHub description and topics** — description is set; topics still to add: `kubernetes`, `k8s`, `k3s`, `crossplane`, `keycloak`, `ephemeral-environments`, `test-environments`, `qa-automation`, `devops`, `platform-engineering`, `oauth2-oidc`.
  - *Accept:* repo page shows description and topics.
- [x] **0.3 Scaffold the repository layout** — `platform/`, `k8s/`, `.github/workflows/`, `docs/adr/`.
  - *Accept:* layout matches README; tracked files present.
- [x] **0.4 Secret hygiene** — platform `.gitignore` covers `.env*`; workload `.env` ignored with `.env.example` committed.
  - *Accept:* `git check-ignore .env` passes in the workload repo; no real secrets in either repo.
- [x] **0.5 Clean design doc** — replaced the draft with `docs/design.md`: consistent architecture, no stale setup instructions or personal details.
  - *Accept:* no contradictions; every command in the doc is valid.

---

## Phase 1 — Workload image pipeline (in the workload repo)

*Goal: containerized workload with externalized config and CI-published images.*

- [x] **1.1 Externalize all config** — Keycloak issuer/client id/client secret and DB settings via env vars; remove unused JPA/MySQL dependency or document why it stays.
  - *Accept:* no hardcoded URLs/secrets in `application.properties`; app starts with only env vars provided.
- [x] **1.2 Build OCI image** — Buildpacks (`./mvnw spring-boot:build-image`) tagged `ghcr.io/arpann2/oauth2-oidc-demo:<tag>`.
  - *Accept:* image runs locally and serves `/login`.
- [~] **1.3 CI publishes images** — on PR (tag `pr-<n>-<sha>`) and on push to `main` (tag `<sha>`); public GHCR package with `packages: write`. Push-to-main path verified (public image pulled and run); PR path pending the first pull request.
  - *Accept:* a PR produces a pullable image under the expected tag.
- [x] **1.4 Local login verification + app unit tests** — Keycloak login works end to end locally; CI runs unit tests with a green check and badge.
  - *Accept:* failing test blocks CI; `/login` → Keycloak → `/profile` returns claims.

---

## Phase 2 — k3s + shared Keycloak (this repo)

*Goal: cluster foundation and shared identity provider on constrained hardware.*

- [~] **2.1 Host bootstrap notes** — `platform/bootstrap/README.md`: swap (2 GiB already active), lid-switch handling, static address, kubeconfig setup.
  - *Accept:* node survives reboot and stays reachable remotely.
- [~] **2.2 Install k3s** — k3s installed on the host; verify `--tls-san` remote access and Traefik ingress.
  - *Accept:* `kubectl get nodes` is `Ready` from a remote client.
- [~] **2.3 Decide ingress host strategy** — nip.io wildcard DNS recorded in `docs/adr/0002-nip-io-ingress-hosts.md`; routing verification pending Keycloak deploy.
  - *Accept:* two distinct test hostnames resolve to the cluster and route through Traefik.
- [~] **2.4 Deploy shared Keycloak** — manifests in `platform/keycloak/` (namespace, PVC, Deployment with memory limits and `-Xmx` cap, Service, Ingress, realm `ephemeral` with `crossplane-admin` client); run `deploy.sh` on the host.
  - *Accept:* Keycloak reachable in-cluster and from a remote client; usage within budget.
- [ ] **2.5 Measure the RAM budget** — table of layer → estimate → actual; verify whether two Spring Boot environments fit comfortably.
  - *Accept:* measured numbers replace estimates in the design doc; concurrency cap adjusted if needed.

---

## Phase 3 — Crossplane + manual environment (this repo)

*Goal: Crossplane-managed identity client and workload deployment.*

- [ ] **3.1 Install Crossplane via Helm** into `crossplane-system`.
  - *Accept:* pods healthy; steps stored in `platform/crossplane/`.
- [ ] **3.2 Configure Keycloak provider** — Provider, `ProviderConfig`, credentials secret (never committed).
  - *Accept:* provider ready and able to list realms.
- [ ] **3.3 Manual env manifests** — namespace, Keycloak `Client`, Deployment (JVM caps), Service, Ingress with per-env host; exact redirect URI, no wildcards.
  - *Accept:* applying the manifests produces a working env reachable at its host.
- [ ] **3.4 Manual destroy walkthrough** — delete everything and verify the Keycloak client is gone.
  - *Accept:* namespace absent **and** client absent from Keycloak (no orphans).

---

## Phase 4 — Self-service API (Crossplane XRD + Composition)

*Goal: a single self-service API for environments.*

- [ ] **4.1 Define `EphemeralEnvironment` XRD** — spec: `prNumber` (or `envName`), `imageTag`, optional `owner`, optional `ttl`; status exposes environment URL.
  - *Accept:* `kubectl explain ephemeralenv.spec` documents the fields.
- [ ] **4.2 Write the Composition** — provisions namespace, Keycloak client (with generated connection secret), Deployment, Service, Ingress; enforces resource limits.
  - *Accept:* one `kubectl apply -f env.yaml` creates a fully working environment.
- [ ] **4.3 Verify teardown via CR deletion** — deleting the custom resource cleans up every child resource.
  - *Accept:* namespace and Keycloak client gone after delete; re-creating the same env works and updates in place.
- [ ] **4.4 ADR: Crossplane Composition over Helm + `envsubst`** — `docs/adr/0004-*.md`.
  - *Accept:* ADR states context, decision, alternatives, consequences.

---

## Phase 5 — CI/CD orchestration

*Goal: automated environment lifecycle driven by CI.*

Build the manual harness first, then wire per-PR automation on top of the same mechanism.

- [ ] **5.1 `deploy-ephemeral.yaml`** — `workflow_dispatch` on the platform repo with inputs `env_name`, `image_tag`: apply the `EphemeralEnvironment` CR on the self-hosted runner and wait for rollout.
  - *Accept:* triggering from the Actions UI yields a live env URL.
- [ ] **5.2 `destroy-ephemeral.yaml`** — `workflow_dispatch` deleting the CR.
  - *Accept:* triggering it removes the env and the Keycloak client.
- [ ] **5.3 Workflow hardening** — inputs validated (`^[a-z0-9-]+$`) and passed via `env:` (never interpolated directly into `run:`); self-hosted runner limited to `workflow_dispatch` and same-repo branches — **never fork PRs**; Actions `concurrency` group serializes runs.
  - *Accept:* a malicious `env_name` cannot inject shell; threat model documented.
- [ ] **5.4 Workload repo PR workflow** — on `pull_request` (`opened`, `reopened`, `synchronize`): build and push `pr-<n>-<sha>`, then cross-repo `repository_dispatch` to the platform repo; on `closed`: dispatch destroy.
  - *Accept:* opening a same-repo PR creates `env-pr-<n>`; pushing a commit updates it in place; closing it destroys it.
- [ ] **5.5 Cross-repo credentials** — fine-grained PAT scoped to the platform repo stored as a workload-repo secret; fork PRs skipped.
  - *Accept:* fork PR shows no deploy job; docs explain why.
- [ ] **5.6 Concurrency cap** — enforce max 2 environments; a third request is rejected or queues.
  - *Accept:* third env request does not exhaust cluster memory.
- [ ] **5.7 End-to-end demo recording** — PR opened → env live → login works → commit updates env → PR closed → env gone.
  - *Accept:* 30–60s GIF/asciinema in `docs/`, linked from README.

---

## Phase 6 — Platform test gates

*Goal: deployed environments must prove themselves before the pipeline succeeds.*

- [ ] **6.1 Post-deploy OIDC e2e gate** — wait for readiness, then perform a real authorization-code flow (`/login` → Keycloak → callback → `/profile`), asserting expected claims and scopes; deploy job fails if the test fails.
  - *Accept:* intentionally breaking the redirect URI makes the deploy workflow red.
- [ ] **6.2 Teardown verification test** — after destroy, assert namespace is gone and the Keycloak client was deleted.
  - *Accept:* a manually created orphan makes the test fail and report it.
- [ ] **6.3 Environment isolation test** — two concurrent envs → distinct client IDs/secrets/redirect URIs; a token issued for env A is rejected by env B.
  - *Accept:* test passes with two concurrent envs and fails if secrets are reused.
- [ ] **6.4 Policy checks** — Kyverno or Conftest rules: every workload has memory limits; no wildcard redirect URIs.
  - *Accept:* a manifest without limits or with `http://*` is rejected in CI.
- [ ] **6.5 Test report artifacts** — upload smoke/e2e results from the workflow.
  - *Accept:* results viewable from the Actions run summary.

---

## Phase 7 — Documentation & release polish

*Goal: clear documentation and reproducible onboarding.*

- [ ] **7.1 Final platform README** — problem, architecture diagram (Mermaid/Excalidraw), demo GIF, quickstart, design decisions, production trade-offs, link to workload repo.
  - *Accept:* a new contributor understands the project in 60 seconds and can reproduce it from the quickstart.
- [ ] **7.2 Workload README** — short; what the app is, how it is tested, link back to the platform repo.
  - *Accept:* both repos link to each other.
- [~] **7.3 ADR set** — two-repo split (done), ingress host strategy (done), Keycloak bootstrap/secrets (done), k3s, Crossplane Composition, self-hosted runner threat model; background explanations live in `docs/notes/`.
  - *Accept:* `docs/adr/` has the full set, each concise.
- [ ] **7.4 Conventional commit history** — incremental, reviewable commits.
  - *Accept:* `git log --oneline` reflects the build history.

---

## Stretch (only after Phase 7)

- [ ] TTL reaper / automatic cleanup of forgotten environments
- [ ] Flux CD or Argo CD for GitOps sync of the shared platform layer (evaluation in `docs/notes/02-gitops-argocd-vs-flux.md`)
- [ ] External Secrets Operator or SOPS/SealedSecrets instead of plain K8s Secrets
- [ ] cert-manager + TLS, real DNS for environment hostnames
- [ ] Lightweight metrics/logging (Prometheus + Grafana if RAM allows, else documented tradeoff)
- [ ] Second workload in the Composition to prove the platform is app-agnostic
- [ ] Rename the workload repo from `oauth2-oidc-demo` to a workload-oriented name
