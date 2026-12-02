#!/usr/bin/env bash
# Forward local port 443 to the ingress VIP through the bastion, so the
# console and OpenShift AI dashboard open in your browser via the hosts file.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SSH_KEY="${SSH_KEY:-$HOME/.ssh/id_ed25519}"
IP=$(terraform -chdir="$ROOT/terraform" output -raw bastion_public_ip)
INGRESS_VIP="${INGRESS_VIP:-10.0.0.253}"

echo "Tunnel: localhost:443 -> $INGRESS_VIP:443 via $IP (Ctrl+C to stop)"
exec sudo ssh -i "$SSH_KEY" \
  -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -o StrictHostKeyChecking=no \
  -N -L "443:$INGRESS_VIP:443" "ec2-user@$IP"
