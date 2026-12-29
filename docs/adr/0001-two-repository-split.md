# Separate workload and platform repositories

The workload (Spring Boot app) and the platform that provisions environments for it live in two repositories: the workload repository builds and publishes images, while this platform repository owns the cluster, shared identity provider, provisioning and deploy automation. This mirrors how teams separate artifact ownership from environment ownership, keeps deployment independent of app source, and lets the platform deploy any image tag.

## Status

accepted

## Considered Options

- **Monorepo** — one repository for app and platform. Simpler CI, but conflates artifact ownership with environment ownership and makes it impossible to deploy an arbitrary workload image.
- **Platform builds the workload image** — the platform repository checks out the workload and builds it. Rejected: couples deployment to app source and duplicates build logic.

## Consequences

- Pull-request automation needs a cross-repository trigger (a dispatch from the workload repository to this one) and a fine-grained token. This is deferred until the manual deploy/destroy workflows are proven.
- The contract between the repositories is the published image: `ghcr.io/arpann2/oauth2-oidc-demo:<tag>`.
- Platform documentation, roadmap and ADRs live here; the workload repository links to this repository.
