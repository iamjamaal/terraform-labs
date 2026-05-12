
provider "aws" {
  region = var.region
}


# DATA SOURCE: Get available AZs dynamically
data "aws_availability_zones" "available" {
  state = "available"
}


# VPC — The Virtual Private Cloud
resource "aws_vpc" "data_platform_vpc" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true  # Allows resources to get DNS names
  enable_dns_support   = true  # Enables DNS resolution within VPC

  tags = {
    Name        = "data-platform-vpc"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# INTERNET GATEWAY
resource "aws_internet_gateway" "data_platform_igw" {
  vpc_id = aws_vpc.data_platform_vpc.id
  # Notice: we reference the VPC we just created above
  # Terraform automatically creates the VPC first

  tags = {
    Name        = "data-platform-igw"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# PUBLIC SUBNET (10.0.1.0/24)
resource "aws_subnet" "public_subnet_1a" {
  vpc_id            = aws_vpc.data_platform_vpc.id
  cidr_block        = var.public_subnet_cidr
  availability_zone = data.aws_availability_zones.available.names[0]
  # [0] = first AZ in the list (eu-north-1a)

  map_public_ip_on_launch = true
  # Resources launched here automatically get a public IP

  tags = {
    Name        = "public-subnet-1a"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# PRIVATE SUBNET 1A (10.0.2.0/24) — Database Layer
resource "aws_subnet" "private_subnet_1a" {
  vpc_id            = aws_vpc.data_platform_vpc.id
  cidr_block        = var.private_subnet_1a_cidr
  availability_zone = data.aws_availability_zones.available.names[0]
  # Same AZ as public subnet

  tags = {
    Name        = "private-subnet-1a"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# PRIVATE SUBNET 1B (10.0.3.0/24) — Compute Layer
# EC2, Lambda, Glue run here
resource "aws_subnet" "private_subnet_1b" {
  vpc_id            = aws_vpc.data_platform_vpc.id
  cidr_block        = var.private_subnet_1b_cidr
  availability_zone = data.aws_availability_zones.available.names[1]
  # [1] = SECOND AZ (eu-north-1b) — different from 1a!

  tags = {
    Name        = "private-subnet-1b"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# ELASTIC IP — Static public IP for NAT Gateway
# NAT Gateway needs a fixed IP address
resource "aws_eip" "nat_eip" {
  domain = "vpc"
  # "vpc" means this IP is for use within a VPC

  depends_on = [aws_internet_gateway.data_platform_igw]
  # Explicit dependency — EIP needs IGW to exist first

  tags = {
    Name        = "nat-gateway-eip"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# NAT GATEWAY — Secure outbound internet access
# Allows private servers to reach internet for updates
resource "aws_nat_gateway" "data_platform_nat" {
  allocation_id = aws_eip.nat_eip.id
  subnet_id     = aws_subnet.public_subnet_1a.id
  # MUST be in public subnet to reach Internet Gateway

  depends_on = [aws_internet_gateway.data_platform_igw]

  tags = {
    Name        = "data-platform-nat"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# ROUTE TABLE 1: Public Route Table
# GPS for public subnet traffic:
# - Traffic within VPC (10.0.0.0/16) → stays local
resource "aws_route_table" "public_route_table" {
  vpc_id = aws_vpc.data_platform_vpc.id

  route {
    cidr_block = "0.0.0.0/0"         # All unknown traffic
    gateway_id = aws_internet_gateway.data_platform_igw.id  # → IGW
  }

  tags = {
    Name        = "public-route-table"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# Associate public route table with public subnet
resource "aws_route_table_association" "public_rta" {
  subnet_id      = aws_subnet.public_subnet_1a.id
  route_table_id = aws_route_table.public_route_table.id
}


# ROUTE TABLE 2: Private Route Table
# GPS for private subnet traffic:
resource "aws_route_table" "private_route_table" {
  vpc_id = aws_vpc.data_platform_vpc.id

  route {
    cidr_block     = "0.0.0.0/0"    # All unknown traffic
    nat_gateway_id = aws_nat_gateway.data_platform_nat.id  # → NAT
  }

  tags = {
    Name        = "private-route-table"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# Associate private route table with BOTH private subnets
resource "aws_route_table_association" "private_rta_1a" {
  subnet_id      = aws_subnet.private_subnet_1a.id
  route_table_id = aws_route_table.private_route_table.id
}

resource "aws_route_table_association" "private_rta_1b" {
  subnet_id      = aws_subnet.private_subnet_1b.id
  route_table_id = aws_route_table.private_route_table.id
}


# SECURITY GROUP 1: Public SG
# Firewall for the public subnet area
resource "aws_security_group" "sg_public_nat" {
  name        = "public-nat"
  description = "Security group for public subnet with NAT Gateway. Allows HTTPS inbound only."
  vpc_id      = aws_vpc.data_platform_vpc.id

  ingress {
    description = "HTTPS from anywhere"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"        # -1 means all protocols
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "public-nat"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# SECURITY GROUP 2: Private Compute SG
# Firewall for EC2, Lambda, Glue in private subnets
resource "aws_security_group" "sg_private_compute" {
  name        = "private-compute"
  description = "Security group for compute in private subnets. Allow internal traffic."
  vpc_id      = aws_vpc.data_platform_vpc.id

  ingress {
    description = "Allow all traffic from within this security group"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true  # "self" means from same security group
  }

  ingress {
    description     = "Allow all traffic from public security group"
    from_port       = 0
    to_port         = 0
    protocol        = "-1"
    security_groups = [aws_security_group.sg_public_nat.id]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "private-compute"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# SECURITY GROUP 3: Private Database SG
# Firewall for RDS databases
resource "aws_security_group" "sg_private_db" {
  name        = "private-db"
  description = "Security group for RDS databases. Only allow from compute layer."
  vpc_id      = aws_vpc.data_platform_vpc.id

  ingress {
    description     = "MySQL from compute subnet"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.sg_private_compute.id]
  }

  ingress {
    description     = "PostgreSQL from compute subnet"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.sg_private_compute.id]
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "private-db"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# VPC ENDPOINT 1: S3 Gateway Endpoint 
# Private servers can reach S3 without going through NAT
resource "aws_vpc_endpoint" "s3_endpoint" {
  vpc_id            = aws_vpc.data_platform_vpc.id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"  # FREE!

  route_table_ids = [aws_route_table.private_route_table.id]
  # Associates with private route table
  # Private servers now reach S3 directly — no NAT needed!

  tags = {
    Name        = "s3-vpc-endpoint"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# VPC ENDPOINT 2: DynamoDB Gateway Endpoint (FREE!)
# Same concept as S3 endpoint but for DynamoDB

resource "aws_vpc_endpoint" "dynamodb_endpoint" {
  vpc_id            = aws_vpc.data_platform_vpc.id
  service_name      = "com.amazonaws.${var.region}.dynamodb"
  vpc_endpoint_type = "Gateway"  # FREE!

  route_table_ids = [aws_route_table.private_route_table.id]

  tags = {
    Name        = "dynamodb-vpc-endpoint"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# VPC ENDPOINT 3: Secrets Manager Interface Endpoint
resource "aws_vpc_endpoint" "secretsmanager_endpoint" {
  vpc_id              = aws_vpc.data_platform_vpc.id
  service_name        = "com.amazonaws.${var.region}.secretsmanager"
  vpc_endpoint_type   = "Interface"  # ~$7/month

  subnet_ids = [
    aws_subnet.private_subnet_1a.id,
    aws_subnet.private_subnet_1b.id
  ]
  # Both private subnets — redundancy across AZs

  security_group_ids  = [aws_security_group.sg_private_compute.id]
  private_dns_enabled = true
  # Enables private DNS so code doesn't need to change

  tags = {
    Name        = "secretsmanager-vpc-endpoint"
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}