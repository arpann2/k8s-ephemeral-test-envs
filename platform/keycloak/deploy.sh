#!/usr/bin/env bash
# Deploy the shared Keycloak instance into the k3s cluster.
#
# Usage:
#   HOST_IP=192.168.1.50 ./deploy.sh
#
# Secrets are generated on first run and kept in the cluster Secret
# "keycloak-credentials"; reruns reuse them. They are never written to git.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NAMESPACE="keycloak"
SECRET_NAME="keycloak-credentials"

: "${HOST_IP:?Set HOST_IP to the cluster host IPv4 address, e.g. HOST_IP=192.168.1.50 ./deploy.sh}"
if ! [[ "${HOST_IP}" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]; then
  echo "HOST_IP must be an IPv4 address (nip.io hostnames embed it)" >&2
  exit 1
fi

command -v kubectl >/dev/null || { echo "kubectl not found in PATH" >&2; exit 1; }
command -v openssl >/dev/null || { echo "openssl not found in PATH" >&2; exit 1; }

kubectl apply -f "${SCRIPT_DIR}/namespace.yaml"

if ! kubectl -n "${NAMESPACE}" get secret "${SECRET_NAME}" >/dev/null 2>&1; then
  ADMIN_USERNAME="${KEYCLOAK_ADMIN_USERNAME:-admin}"
  ADMIN_PASSWORD="${KEYCLOAK_ADMIN_PASSWORD:-$(openssl rand -hex 24)}"
  CROSSPLANE_SECRET="${CROSSPLANE_ADMIN_CLIENT_SECRET:-$(openssl rand -hex 24)}"
  kubectl -n "${NAMESPACE}" create secret generic "${SECRET_NAME}" \
    --from-literal=admin-username="${ADMIN_USERNAME}" \
    --from-literal=admin-password="${ADMIN_PASSWORD}" \
    --from-literal=crossplane-admin-client-secret="${CROSSPLANE_SECRET}"
else
  CROSSPLANE_SECRET="$(kubectl -n "${NAMESPACE}" get secret "${SECRET_NAME}" \
    -o jsonpath='{.data.crossplane-admin-client-secret}' | base64 -d)"
fi

# Render the realm import with the generated service-account secret.
rendered_realm="$(mktemp)"
trap 'rm -f "${rendered_realm}"' EXIT
sed "s|\${CROSSPLANE_ADMIN_CLIENT_SECRET}|${CROSSPLANE_SECRET}|g" \
  "${SCRIPT_DIR}/realm/ephemeral-realm.json" > "${rendered_realm}"
kubectl -n "${NAMESPACE}" create configmap keycloak-realm-import \
  --from-file=ephemeral-realm.json="${rendered_realm}" \
  --dry-run=client -o yaml | kubectl -n "${NAMESPACE}" apply -f -

render_and_apply() {
  sed "s|\${HOST_IP}|${HOST_IP}|g" "$1" | kubectl apply -f -
}

render_and_apply "${SCRIPT_DIR}/pvc.yaml"
render_and_apply "${SCRIPT_DIR}/deployment.yaml"
render_and_apply "${SCRIPT_DIR}/service.yaml"
render_and_apply "${SCRIPT_DIR}/ingress.yaml"

kubectl -n "${NAMESPACE}" rollout status deployment/keycloak --timeout=240s

cat <<EOF

Keycloak is deployed.

  Issuer URL: http://keycloak.${HOST_IP}.nip.io/realms/ephemeral
  Admin URL:  http://keycloak.${HOST_IP}.nip.io/admin

Retrieve credentials (never stored in git):

  kubectl -n ${NAMESPACE} get secret ${SECRET_NAME} -o jsonpath='{.data.admin-username}' | base64 -d; echo
  kubectl -n ${NAMESPACE} get secret ${SECRET_NAME} -o jsonpath='{.data.admin-password}' | base64 -d; echo
  kubectl -n ${NAMESPACE} get secret ${SECRET_NAME} -o jsonpath='{.data.crossplane-admin-client-secret}' | base64 -d; echo
EOF
