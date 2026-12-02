# ---------- General ----------
variable "region" {
  type    = string
  default = "us-east-1"
}

variable "availability_zone" {
  type    = string
  default = "us-east-1a"
}

variable "cluster_name" {
  type    = string
  default = "ocp-aws"
}

variable "base_domain" {
  type    = string
  default = "corp.internal"
}

variable "owner" {
  type    = string
  default = "platform-team"
}

# ---------- Network ----------
variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  type    = string
  default = "10.0.0.0/24"
}

variable "private_subnet_cidr" {
  type    = string
  default = "10.0.1.0/24"
}

variable "admin_cidr" {
  description = "Your public IP in CIDR form, allowed to SSH to the bastion"
  type        = string
}

# ---------- Bastion ----------
variable "bastion_instance_type" {
  type    = string
  default = "m6i.large"
}

variable "bastion_private_ip" {
  type    = string
  default = "10.0.0.100"
}

variable "api_vip" {
  description = "Secondary IP on the bastion used by HAProxy for API (6443) and MCS (22623)"
  type        = string
  default     = "10.0.0.254"
}

variable "ingress_vip" {
  description = "Secondary IP on the bastion used by HAProxy for ingress (80/443)"
  type        = string
  default     = "10.0.0.253"
}

variable "quay_volume_size" {
  type    = number
  default = 800
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

# ---------- Cluster nodes (filled by deploy.sh in later phases) ----------
variable "rhcos_ami" {
  type    = string
  default = ""
}

variable "infra_id" {
  type    = string
  default = ""
}

variable "bootstrap_enabled" {
  type    = bool
  default = false
}

variable "master_count" {
  type    = number
  default = 0
}

variable "worker_count" {
  type    = number
  default = 0
}

variable "master_instance_type" {
  type    = string
  default = "m6i.xlarge"
}

variable "worker_instance_type" {
  type    = string
  default = "m6i.2xlarge"
}

variable "bootstrap_ip" {
  type    = string
  default = "10.0.1.10"
}

variable "master_ip_offset" {
  description = "Masters get 10.0.1.<offset+index>"
  type        = number
  default     = 11
}

variable "worker_ip_offset" {
  description = "Workers get 10.0.1.<offset+index>"
  type        = number
  default     = 14
}
