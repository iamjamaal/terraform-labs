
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
  description = "AWS region — must match Lab 1 and Lab 2"
  type        = string
  default     = "eu-north-1"
}

variable "account_id" {
  description = "AWS Account ID — makes bucket name globally unique"
  type        = string
  default     = "834424012278"
}