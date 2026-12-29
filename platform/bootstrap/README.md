# Host Bootstrap

Reference steps for the single-node k3s host. Replace `<host-ip>` with the host's stable LAN address (kept out of this repository).

## Swap

Swap is disk-backed overflow memory used when RAM fills; it prevents the OOM killer from terminating JVM processes, at the cost of speed. Check what is active:

```bash
free -h
swapon --show
```

The host currently has 2 GiB of swap active, which is enough to start. Expand to 4 GiB if swap usage grows once Keycloak, Crossplane and two environments are running:

```bash
# only if no swapfile exists yet (check `swapon --show` first)
sudo fallocate -l 4G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
```

## Lid switch (laptop hosts)

If the host is a laptop that will run with the lid closed:

```bash
sudo mkdir -p /etc/systemd/logind.conf.d
sudo tee /etc/systemd/logind.conf.d/10-ignore-lid.conf >/dev/null <<'EOF'
[Login]
HandleLidSwitch=ignore
HandleLidSwitchExternalPower=ignore
HandleLidSwitchDocked=ignore
EOF
sudo systemctl restart systemd-logind
```

## Stable address

Ingress hostnames embed the host address (`<host-ip>`), so it must stay stable across reboots: configure a static address on the host or a DHCP reservation on the router.

## Install k3s

```bash
curl -sfL https://get.k3s.io | sh -s - --tls-san <host-ip>
```

`--tls-san <host-ip>` adds the host address to the Kubernetes API server certificate so remote `kubectl` clients can verify TLS.

## Kubeconfig for the current user

`kubectl` falls back to `localhost:8080` when no kubeconfig exists. Copy k3s's kubeconfig:

```bash
mkdir -p ~/.kube
sudo cat /etc/rancher/k3s/k3s.yaml > ~/.kube/config
chmod 600 ~/.kube/config
kubectl get nodes
```

For remote access from another machine, copy the same file there and replace `https://127.0.0.1:6443` with `https://<host-ip>:6443`.

## Verify

```bash
kubectl get nodes
kubectl get pods -A
kubectl get ingressclass   # should list traefik
```
