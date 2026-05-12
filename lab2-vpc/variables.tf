variable "project_name" {
  description = "Name of the project"
  type        = string
  default     = "terraform-labs"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "eu-north-1"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC — 65,536 IP addresses"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR for public subnet — 256 IPs, hosts NAT Gateway"
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_1a_cidr" {
  description = "CIDR for first private subnet — for databases"
  type        = string
  default     = "10.0.2.0/24"
}

variable "private_subnet_1b_cidr" {
  description = "CIDR for second private subnet — for compute/apps"
  type        = string
  default     = "10.0.3.0/24"
}