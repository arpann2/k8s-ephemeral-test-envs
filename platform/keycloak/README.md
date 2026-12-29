# Shared Keycloak

One Keycloak instance shared by all ephemeral environments, in the `keycloak` namespace.

| File | Purpose |
|---|---|
| `namespace.yaml` | `keycloak` namespace |
| `pvc.yaml` | Persistent storage for Keycloak's embedded H2 database |
| `deployment.yaml` | Keycloak (`start-dev --import-realm`), JVM and container memory caps, probes |
| `service.yaml` | ClusterIP service on port 80 |
| `ingress.yaml` | Traefik Ingress for `keycloak.<HOST_IP>.nip.io` |
| `realm/ephemeral-realm.json` | Realm `ephemeral` and the `crossplane-admin` service client |
| `deploy.sh` | Renders `${HOST_IP}` and the client secret, applies everything |

## Deploy

Run on the k3s host (with `kubectl` configured as described in `platform/bootstrap/README.md`):

```bash
cd platform/keycloak
HOST_IP=<host-ip> ./deploy.sh
```

The script generates the admin password and `crossplane-admin` client secret on first run and stores them in the `keycloak-credentials` Secret. Reruns reuse the existing Secret.

## Verify

```bash
kubectl -n keycloak get pods,svc,ingress
kubectl -n keycloak logs deployment/keycloak --tail=50

# From the host or any LAN client:
curl -sf http://keycloak.<host-ip>.nip.io/realms/ephemeral/.well-known/openid-configuration | head -c 200
```

Read the generated credentials (never commit them):

```bash
kubectl -n keycloak get secret keycloak-credentials -o jsonpath='{.data.admin-username}' | base64 -d; echo
kubectl -n keycloak get secret keycloak-credentials -o jsonpath='{.data.admin-password}' | base64 -d; echo
kubectl -n keycloak get secret keycloak-credentials -o jsonpath='{.data.crossplane-admin-client-secret}' | base64 -d; echo
```

## Notes

- Realm import runs only when the realm does not exist yet. To re-import after changing `realm/ephemeral-realm.json`, delete the realm in the admin console (or reset the PVC) and restart the pod.
- The `crossplane-admin` client uses the client-credentials grant with the `realm-admin` role of `realm-management`; its token lets Crossplane create and delete per-environment clients in the `ephemeral` realm.
- HTTP is used on the LAN for now; TLS is a stretch goal (real DNS + cert-manager).
