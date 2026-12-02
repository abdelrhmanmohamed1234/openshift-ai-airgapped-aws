output "bastion_public_ip" {
  value = aws_eip.bastion.public_ip
}

output "bastion_ssh" {
  value = "ssh ec2-user@${aws_eip.bastion.public_ip}"
}

output "quay_volume_id" {
  value = aws_ebs_volume.quay.id
}

output "master_ips" {
  value = aws_instance.master[*].private_ip
}

output "worker_ips" {
  value = aws_instance.worker[*].private_ip
}

output "operator_secret_count" {
  value = length(local.operator_secrets)
}
