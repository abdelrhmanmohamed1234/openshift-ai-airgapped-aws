# ---------------------------------------------------------------------------
# Operator IAM users (credentialsMode: Manual)
#
# The bastion extracts the CredentialsRequests from the release image and
# renders one policy per request into iam-policies/ (see the "prepare" phase).
# Until that file exists this map is empty, so the first apply creates nothing.
# ---------------------------------------------------------------------------
locals {
  secrets_index   = "${path.module}/iam-policies/secrets.json"
  operator_secrets = fileexists(local.secrets_index) ? jsondecode(file(local.secrets_index)) : {}
}

resource "aws_iam_user" "operator" {
  for_each = local.operator_secrets

  name = "${var.cluster_name}-${trimprefix(each.value.namespace, "openshift-")}"
}

resource "aws_iam_user_policy" "operator" {
  for_each = local.operator_secrets

  name   = each.key
  user   = aws_iam_user.operator[each.key].name
  policy = file("${path.module}/iam-policies/${each.key}.json")
}

resource "aws_iam_access_key" "operator" {
  for_each = local.operator_secrets

  user = aws_iam_user.operator[each.key].name
}

resource "local_sensitive_file" "operator_secret" {
  for_each = local.operator_secrets

  filename        = "${path.module}/manifests-secrets/99_${each.key}-secret.yaml"
  file_permission = "0600"
  content = yamlencode({
    apiVersion = "v1"
    kind       = "Secret"
    metadata = {
      name      = each.value.name
      namespace = each.value.namespace
    }
    stringData = {
      aws_access_key_id     = aws_iam_access_key.operator[each.key].id
      aws_secret_access_key = aws_iam_access_key.operator[each.key].secret
    }
  })
}

# ---------------------------------------------------------------------------
# Node instance profiles
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "master" {
  name               = "${var.cluster_name}-master-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy" "master" {
  name = "${var.cluster_name}-master-policy"
  role = aws_iam_role.master.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ec2:*", "elasticloadbalancing:*", "iam:PassRole", "s3:GetObject"]
      Resource = "*"
    }]
  })
}

resource "aws_iam_instance_profile" "master" {
  name = "${var.cluster_name}-master-profile"
  role = aws_iam_role.master.name
}

resource "aws_iam_role" "worker" {
  name               = "${var.cluster_name}-worker-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy" "worker" {
  name = "${var.cluster_name}-worker-policy"
  role = aws_iam_role.worker.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ec2:DescribeInstances", "ec2:DescribeRegions"]
      Resource = "*"
    }]
  })
}

resource "aws_iam_instance_profile" "worker" {
  name = "${var.cluster_name}-worker-profile"
  role = aws_iam_role.worker.name
}
