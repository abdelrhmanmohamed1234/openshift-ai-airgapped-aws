data "aws_ami" "centos_stream9" {
  most_recent = true
  owners      = ["125523088429"]

  filter {
    name   = "name"
    values = ["CentOS Stream 9 x86_64*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

resource "aws_key_pair" "admin" {
  key_name   = "${var.cluster_name}-admin"
  public_key = file(pathexpand(var.ssh_public_key_path))
}

resource "aws_instance" "bastion" {
  ami                    = data.aws_ami.centos_stream9.id
  instance_type          = var.bastion_instance_type
  subnet_id              = aws_subnet.public.id
  private_ip             = var.bastion_private_ip
  secondary_private_ips  = [var.api_vip, var.ingress_vip]
  vpc_security_group_ids = [aws_security_group.bastion.id]
  key_name               = aws_key_pair.admin.key_name

  root_block_device {
    volume_size = 50
    volume_type = "gp3"
  }

  tags = { Name = "${var.cluster_name}-bastion" }
}

resource "aws_eip" "bastion" {
  instance = aws_instance.bastion.id
  domain   = "vpc"
  tags     = { Name = "${var.cluster_name}-bastion-eip" }
}

resource "aws_ebs_volume" "quay" {
  availability_zone = var.availability_zone
  size              = var.quay_volume_size
  type              = "gp3"
  tags              = { Name = "${var.cluster_name}-quay-data" }
}

resource "aws_volume_attachment" "quay" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.quay.id
  instance_id = aws_instance.bastion.id
}
