# k8s-ephemeral-test-envs

[![Status: in progress](https://img.shields.io/badge/status-in%20progress-yellow?style=flat-square)](docs/ROADMAP.md)

![Kubernetes](https://img.shields.io/badge/Kubernetes-326CE5?style=flat-square&logo=kubernetes&logoColor=white)
![k3s](https://img.shields.io/badge/k3s-FFC61C?style=flat-square)
![Crossplane](https://img.shields.io/badge/Crossplane-7D4EE7?style=flat-square&logo=crossplane&logoColor=white)
![Keycloak](https://img.shields.io/badge/Keycloak-008AAA?style=flat-square&logo=keycloak&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/GitHub_Actions-2088FF?style=flat-square&logo=githubactions&logoColor=white)
![OAuth2/OIDC](https://img.shields.io/badge/OAuth2%2FOIDC-4B5563?style=flat-square)

Self-service **ephemeral test environments** on Kubernetes (k3s), driven by Crossplane, Keycloak and GitHub Actions.

Every pull request to the workload repository gets its own disposable, OAuth2/OIDC-protected environment — provisioned on demand, verified by automated tests, and destroyed when the pull request closes.

> **Status:** early scaffold. The platform is being built phase by phase; see [`docs/ROADMAP.md`](docs/ROADMAP.md).

## Repositories

| Repository | Role |
|---|---|
| [`oauth2-oidc-demo`](https://github.com/arpann2/oauth2-oidc-demo) | Workload under test — Spring Boot app with Keycloak login; publishes container images |
| `k8s-ephemeral-test-envs` (this repo) | Platform — k3s, shared Keycloak, Crossplane, provisioning, deploy/destroy automation, platform tests |

The split and its consequences are recorded in [`docs/adr/0001-two-repository-split.md`](docs/adr/0001-two-repository-split.md).

## Layout

```
docs/                  design notes, roadmap, ADRs
  adr/                 architecture decision records
  notes/               background explanations and trade-offs
platform/
  bootstrap/           host preparation and k3s installation
  keycloak/            shared identity provider
  crossplane/          providers, ProviderConfig, XRD and Composition
k8s/                   example EphemeralEnvironment manifests
.github/workflows/     deploy/destroy and automation workflows
```

## Documentation

- [Roadmap](docs/ROADMAP.md)
- [Glossary](GLOSSARY.md)
- [Design](docs/design.md)
- [Design notes](docs/notes/README.md)
- [ADR-0001: two-repository split](docs/adr/0001-two-repository-split.md)
- [ADR-0002: nip.io ingress hosts](docs/adr/0002-nip-io-ingress-hosts.md)
- [ADR-0003: Keycloak bootstrap and secrets](docs/adr/0003-keycloak-bootstrap-and-secrets.md)

## Security

- No secrets are committed. Local values live in `.env` (ignored); only placeholders are committed.
- The self-hosted runner is restricted to trusted, same-repository workflows. Pull requests from forks are never executed on it.
