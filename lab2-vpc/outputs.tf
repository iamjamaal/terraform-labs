

output "vpc_id" {
  description = "VPC ID — needed for all future labs"
  value       = aws_vpc.data_platform_vpc.id
}

output "public_subnet_id" {
  description = "Public subnet ID"
  value       = aws_subnet.public_subnet_1a.id
}

output "private_subnet_1a_id" {
  description = "Private subnet 1a ID — for databases"
  value       = aws_subnet.private_subnet_1a.id
}

output "private_subnet_1b_id" {
  description = "Private subnet 1b ID — for compute"
  value       = aws_subnet.private_subnet_1b.id
}

output "sg_public_nat_id" {
  description = "Public security group ID"
  value       = aws_security_group.sg_public_nat.id
}

output "sg_private_compute_id" {
  description = "Compute security group ID — needed for Lab 3"
  value       = aws_security_group.sg_private_compute.id
}

output "sg_private_db_id" {
  description = "Database security group ID"
  value       = aws_security_group.sg_private_db.id
}

output "nat_gateway_id" {
  description = "NAT Gateway ID — REMEMBER TO DELETE THIS after labs!"
  value       = aws_nat_gateway.data_platform_nat.id
}