# RHCOS nodes boot with a small "pointer" ignition that tells them to fetch
# the real config from httpd on the bastion.
locals {
  ignition_base = "http://${var.bastion_private_ip}:8080/ocp"

  cluster_tag = var.infra_id != "" ? { "kubernetes.io/cluster/${var.infra_id}" = "owned" } : {}

  pointer_ignition = {
    for role in ["bootstrap", "master", "worker"] : role => jsonencode({
      ignition = {
        version = "3.2.0"
        config  = { merge = [{ source = "${local.ignition_base}/${role}.ign" }] }
      }
    })
  }

  private_prefix = join(".", slice(split(".", cidrhost(var.private_subnet_cidr, 0)), 0, 3))
}

resource "aws_instance" "bootstrap" {
  count = var.bootstrap_enabled ? 1 : 0

  ami                    = var.rhcos_ami
  instance_type          = var.master_instance_type
  subnet_id              = aws_subnet.private.id
  private_ip             = var.bootstrap_ip
  vpc_security_group_ids = [aws_security_group.nodes.id]
  iam_instance_profile   = aws_iam_instance_profile.master.name
  user_data              = local.pointer_ignition["bootstrap"]

  root_block_device {
    volume_size = 120
    volume_type = "gp3"
  }

  tags = merge(local.cluster_tag, { Name = "${var.cluster_name}-bootstrap" })

  lifecycle {
    precondition {
      condition     = var.rhcos_ami != "" && var.infra_id != ""
      error_message = "rhcos_ami and infra_id must be set before creating nodes."
    }
  }
}

resource "aws_instance" "master" {
  count = var.master_count

  ami                    = var.rhcos_ami
  instance_type          = var.master_instance_type
  subnet_id              = aws_subnet.private.id
  private_ip             = "${local.private_prefix}.${var.master_ip_offset + count.index}"
  vpc_security_group_ids = [aws_security_group.nodes.id]
  iam_instance_profile   = aws_iam_instance_profile.master.name
  user_data              = local.pointer_ignition["master"]

  root_block_device {
    volume_size = 120
    volume_type = "gp3"
  }

  tags = merge(local.cluster_tag, { Name = "${var.cluster_name}-master-${count.index + 1}" })

  lifecycle {
    precondition {
      condition     = var.rhcos_ami != "" && var.infra_id != ""
      error_message = "rhcos_ami and infra_id must be set before creating nodes."
    }
  }
}

resource "aws_instance" "worker" {
  count = var.worker_count

  ami                    = var.rhcos_ami
  instance_type          = var.worker_instance_type
  subnet_id              = aws_subnet.private.id
  private_ip             = "${local.private_prefix}.${var.worker_ip_offset + count.index}"
  vpc_security_group_ids = [aws_security_group.nodes.id]
  iam_instance_profile   = aws_iam_instance_profile.worker.name
  user_data              = local.pointer_ignition["worker"]

  root_block_device {
    volume_size = 120
    volume_type = "gp3"
  }

  tags = merge(local.cluster_tag, { Name = "${var.cluster_name}-worker-${count.index + 1}" })

  lifecycle {
    precondition {
      condition     = var.rhcos_ami != "" && var.infra_id != ""
      error_message = "rhcos_ami and infra_id must be set before creating nodes."
    }
  }
}
