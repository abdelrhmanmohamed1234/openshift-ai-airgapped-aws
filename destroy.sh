#!/usr/bin/env bash
# Destroy everything deploy.sh created, including EBS volumes the cluster
# created itself through the CSI driver (Terraform does not know about them).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="$ROOT/terraform"
REGION="${AWS_REGION:-us-east-1}"

read -r -p "This deletes the whole environment. Type 'destroy' to continue: " answer
[[ "$answer" == "destroy" ]] || { echo "Aborted"; exit 1; }

INFRA_ID=""
if [[ -f "$TF_DIR/cluster.auto.tfvars" ]]; then
  INFRA_ID=$(awk -F'"' '/^infra_id/ {print $2}' "$TF_DIR/cluster.auto.tfvars")
fi

# admin_cidr is required by Terraform even for destroy
if [[ ! -f "$TF_DIR/admin.auto.tfvars" ]]; then
  echo 'admin_cidr = "127.0.0.1/32"' > "$TF_DIR/admin.auto.tfvars"
fi

echo "==> terraform destroy"
terraform -chdir="$TF_DIR" destroy -auto-approve -input=false

if [[ -n "$INFRA_ID" ]]; then
  echo "==> Deleting volumes tagged kubernetes.io/cluster/$INFRA_ID"
  for v in $(aws ec2 describe-volumes --region "$REGION" \
      --filters "Name=tag-key,Values=kubernetes.io/cluster/$INFRA_ID" "Name=status,Values=available" \
      --query 'Volumes[].VolumeId' --output text); do
    aws ec2 delete-volume --region "$REGION" --volume-id "$v" && echo "    deleted $v"
  done
fi

echo "==> Removing generated files"
rm -rf "$ROOT/.state" \
       "$TF_DIR/cluster.auto.tfvars" "$TF_DIR/phase.auto.tfvars" \
       "$TF_DIR/iam-policies" "$TF_DIR/manifests-secrets" \
       "$ROOT/ansible/inventory/hosts.ini"

echo "==> Leftover check (all should be empty)"
aws ec2 describe-instances --region "$REGION" \
  --filters Name=instance-state-name,Values=pending,running,stopping,stopped \
            "Name=tag:Project,Values=ocp-aws" \
  --query 'Reservations[].Instances[].InstanceId' --output text
aws ec2 describe-volumes --region "$REGION" --filters "Name=tag:Project,Values=ocp-aws" \
  --query 'Volumes[].VolumeId' --output text
echo "Done."
