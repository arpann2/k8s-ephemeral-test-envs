# Use nip.io wildcard DNS for ingress hostnames

The platform runs on a single-node k3s host with one LAN address and no managed DNS zone. Every environment needs a unique browser-facing hostname so that each Keycloak client can have an exact, non-wildcard redirect URI, while Traefik (bundled with k3s) routes incoming requests by `Host` header on port 80.

We use **nip.io** wildcard DNS: any hostname of the form `<anything>.<host-ip>.nip.io` resolves to `<host-ip>`. The shared Keycloak is served at `keycloak.<host-ip>.nip.io`; each pull-request environment at `pr-<n>.<host-ip>.nip.io`, routed by a per-environment Traefik Ingress rule. The host address is never committed: manifests use the placeholder `${HOST_IP}`, substituted at deploy time. Redirect URIs are therefore exact per environment, e.g. `http://pr-<n>.<host-ip>.nip.io/login/oauth2/code/keycloak`.

## Status

accepted

## Considered Options

- **`/etc/hosts` entries per environment** — manual client-side setup for every new PR; breaks automation.
- **Path-based routing** (e.g. `http://<host-ip>/env/pr-<n>/`) — requires context-path handling in the workload and complicates redirect URIs and cookies.
- **NodePort per environment** — exposes random ports instead of hostnames; redirect URIs become port-based and fragile.
- **Real domain with wildcard DNS** — cleaner long-term (and required for TLS), but needs a registered domain; the same Ingress rules can switch to it later.

## Consequences

- Browsers need internet DNS to resolve nip.io names, and must reach the host on port 80 over the LAN; nip.io only resolves names — traffic goes directly to the host.
- The private host address appears in runtime URLs but not in the repository.
- Plain HTTP is used until TLS is added (stretch goal: cert-manager + real domain).
