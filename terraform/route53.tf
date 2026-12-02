resource "aws_route53_zone" "private" {
  name = var.base_domain

  vpc {
    vpc_id = aws_vpc.main.id
  }
}

locals {
  dns_records = {
    "bastion"                         = var.bastion_private_ip
    "api.${var.cluster_name}"         = var.api_vip
    "api-int.${var.cluster_name}"     = var.api_vip
    "*.apps.${var.cluster_name}"      = var.ingress_vip
  }
}

resource "aws_route53_record" "cluster" {
  for_each = local.dns_records

  zone_id = aws_route53_zone.private.zone_id
  name    = "${each.key}.${var.base_domain}"
  type    = "A"
  ttl     = 300
  records = [each.value]
}
