

provider "aws" {
  region = var.region
}


# LOCALS — Computed values used throughout this file
locals {
  # Bucket names must be globally unique across ALL of AWS
  # Including account ID guarantees uniqueness
  main_bucket_name = "data-lake-prod-${var.account_id}"
  logs_bucket_name = "data-lake-logs-${var.account_id}"

  # Common tags applied to every resource
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
    Owner       = "DataEngineering"
    CostCenter  = "DataPlatform"
  }
}

# MAIN DATA LAKE BUCKET
# primary S3 bucket for all data
resource "aws_s3_bucket" "data_lake_main" {
  bucket = local.main_bucket_name
  # Using local instead of var because it's a computed value

  tags = merge(local.common_tags, {
    Name    = local.main_bucket_name
    Purpose = "Main data lake storage"
  })
  # merge() combines two tag maps into one
}

# Block ALL public access — data must never be exposed
resource "aws_s3_bucket_public_access_block" "data_lake_main_public_access" {
  bucket = aws_s3_bucket.data_lake_main.id

  block_public_acls       = true  # Block new public ACLs
  block_public_policy     = true  # Block public bucket policies
  ignore_public_acls      = true  # Ignore existing public ACLs
  restrict_public_buckets = true  # Restrict public bucket access

}


# ENCRYPTION — SSE-S3 (AES256)
# GDPR: "encrypt personal data"
# HIPAA: "encrypt health data"
# Company policy: "All data must be encrypted"
# SSE-S3 = Server Side Encryption using S3 managed keys
resource "aws_s3_bucket_server_side_encryption_configuration" "data_lake_main_encryption" {
  bucket = aws_s3_bucket.data_lake_main.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"  # SSE-S3 encryption
    }
    bucket_key_enabled = true
    # Reduces encryption costs by using a bucket-level key
  }
}


# VERSIONING
# Keeps all versions of every file
# Why? Accidental deletion? Roll back to previous version
resource "aws_s3_bucket_versioning" "data_lake_main_versioning" {
  bucket = aws_s3_bucket.data_lake_main.id

  versioning_configuration {
    status = "Enabled"
  }
}


# SERVER ACCESS LOGGING
# Every request to the bucket gets logged
# Who accessed what file and when
# Required for compliance audits (SOC2, HIPAA, GDPR)
# Logs go to a SEPARATE bucket (logs bucket)
resource "aws_s3_bucket_logging" "data_lake_main_logging" {
  bucket = aws_s3_bucket.data_lake_main.id

  target_bucket = aws_s3_bucket.data_lake_logs.id
  target_prefix = "s3-access-logs/data-lake-main/"
  # All logs stored under this prefix in logs bucket
}


# BUCKET POLICY
# Fine-grained access control beyond IAM policies
# Enforces: Only encrypted uploads allowed
# Enforces: Only HTTPS requests (no plain HTTP)
resource "aws_s3_bucket_policy" "data_lake_main_policy" {
  bucket = aws_s3_bucket.data_lake_main.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # Statement 1: Deny unencrypted uploads
      # Even if IAM allows it, this DENIES it
      {
        Sid    = "DenyUnencryptedUploads"
        Effect = "Deny"
        Principal = "*"  # Applies to everyone
        Action = "s3:PutObject"
        Resource = "${aws_s3_bucket.data_lake_main.arn}/*"
        Condition = {
          StringNotEquals = {
            "s3:x-amz-server-side-encryption" = "AES256"
          }
        }
      },
      # Statement 2: Deny non-HTTPS requests
      # Ensures data travels encrypted in transit
      {
        Sid    = "DenyNonHTTPS"
        Effect = "Deny"
        Principal = "*"
        Action = "s3:*"
        Resource = [
          aws_s3_bucket.data_lake_main.arn,
          "${aws_s3_bucket.data_lake_main.arn}/*"
        ]
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
            # Deny if NOT using HTTPS
          }
        }
      }
    ]
  })

  depends_on = [aws_s3_bucket_public_access_block.data_lake_main_public_access]
}


# LIFECYCLE POLICIES
# Automatically manage data through its lifecycle
# Saves money by moving old data to cheaper storage
#
# S3 Storage Classes (cheapest to most expensive):
# S3 Glacier Instant → archive, instant retrieval
# S3 Glacier Flexible → archive, hours to retrieve
# S3 Standard → active data, expensive
# Lifecycle Policy 1: Archive processed data after 90 days
resource "aws_s3_bucket_lifecycle_configuration" "data_lake_main_lifecycle" {
  bucket = aws_s3_bucket.data_lake_main.id

  # Rule 1: Archive processed data
  rule {
    id     = "archive-processed-data"
    status = "Enabled"

    filter {
      prefix = "processed/"  # Only applies to processed/ folder
    }

    transition {
      days          = 90
      storage_class = "GLACIER_IR"
      # After 90 days → move to Glacier Instant Retrieval
      # Saves ~68% on storage costs!
    }
  }

  # Rule 2: Delete temp data after 7 days
  rule {
    id     = "delete-temp-data"
    status = "Enabled"

    filter {
      prefix = "temp/"  # Only applies to temp/ folder
    }

    expiration {
      days = 7  # Delete after 7 days — temp data isn't needed
    }
  }

  # Rule 3: Archive then delete after 7 years (compliance)
  rule {
    id     = "compliance-archive"
    status = "Enabled"

    filter {
      prefix = "raw/"  # Applies to raw data
    }

    transition {
      days          = 365   # After 1 year → Glacier
      storage_class = "GLACIER"
    }

    expiration {
      days = 2555  # After 7 years → delete (7 × 365 = 2555)
      # Many regulations require 7-year retention
    }
  }

  depends_on = [aws_s3_bucket_versioning.data_lake_main_versioning]
}


# FOLDER STRUCTURE
resource "aws_s3_object" "folder_raw" {
  bucket       = aws_s3_bucket.data_lake_main.id
  key          = "raw/"           
  content      = ""
  content_type = "application/x-directory"

  server_side_encryption = "AES256"
  # Every object needs encryption even empty folders
}

resource "aws_s3_object" "folder_processed" {
  bucket                 = aws_s3_bucket.data_lake_main.id
  key                    = "processed/"
  content                = ""
  content_type           = "application/x-directory"
  server_side_encryption = "AES256"
}

resource "aws_s3_object" "folder_curated" {
  bucket                 = aws_s3_bucket.data_lake_main.id
  key                    = "curated/"
  content                = ""
  content_type           = "application/x-directory"
  server_side_encryption = "AES256"
}

resource "aws_s3_object" "folder_temp" {
  bucket                 = aws_s3_bucket.data_lake_main.id
  key                    = "temp/"
  content                = ""
  content_type           = "application/x-directory"
  server_side_encryption = "AES256"
}

resource "aws_s3_object" "folder_archive" {
  bucket                 = aws_s3_bucket.data_lake_main.id
  key                    = "archive/"
  content                = ""
  content_type           = "application/x-directory"
  server_side_encryption = "AES256"
}


# LOGS BUCKET
resource "aws_s3_bucket" "data_lake_logs" {
  bucket = local.logs_bucket_name

  tags = merge(local.common_tags, {
    Name    = local.logs_bucket_name
    Purpose = "Audit logs for data lake access"
  })
}

# Logs bucket also needs public access blocked
resource "aws_s3_bucket_public_access_block" "data_lake_logs_public_access" {
  bucket = aws_s3_bucket.data_lake_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Logs bucket encryption
resource "aws_s3_bucket_server_side_encryption_configuration" "data_lake_logs_encryption" {
  bucket = aws_s3_bucket.data_lake_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Logs bucket lifecycle — delete logs after 90 days
resource "aws_s3_bucket_lifecycle_configuration" "data_lake_logs_lifecycle" {
  bucket = aws_s3_bucket.data_lake_logs.id

  rule {
    id     = "delete-old-logs"
    status = "Enabled"

    filter {
      prefix = ""  # Applies to all objects
    }

    expiration {
      days = 90  # Logs older than 90 days auto-deleted
    }
  }
}


# CLOUDTRAIL
# Tracks ALL API calls to your AWS account
# Required for: security audits, compliance, debugging
resource "aws_cloudtrail" "data_lake_trail" {
  name                          = "${var.project_name}-data-lake-trail"
  s3_bucket_name                = aws_s3_bucket.data_lake_logs.id
  s3_key_prefix                 = "cloudtrail"
  include_global_service_events = true
  # Captures IAM, STS events too (not just S3)
  is_multi_region_trail         = true
  # Tracks activity across ALL regions
  enable_log_file_validation    = true
  # Detects if log files were tampered with

  event_selector {
    read_write_type           = "All"
    include_management_events = true

    data_resource {
      type   = "AWS::S3::Object"
      values = ["${aws_s3_bucket.data_lake_main.arn}/"]
      # Track all S3 object-level operations
    }
  }

  tags = local.common_tags

  depends_on = [aws_s3_bucket_policy.data_lake_logs_policy]
}

# CloudTrail needs permission to write to S3
resource "aws_s3_bucket_policy" "data_lake_logs_policy" {
  bucket = aws_s3_bucket.data_lake_logs.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AWSCloudTrailAclCheck"
        Effect = "Allow"
        Principal = {
          Service = "cloudtrail.amazonaws.com"
        }
        Action   = "s3:GetBucketAcl"
        Resource = aws_s3_bucket.data_lake_logs.arn
      },
      {
        Sid    = "AWSCloudTrailWrite"
        Effect = "Allow"
        Principal = {
          Service = "cloudtrail.amazonaws.com"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.data_lake_logs.arn}/cloudtrail/AWSLogs/${var.account_id}/*"
        Condition = {
          StringEquals = {
            "s3:x-amz-acl" = "bucket-owner-full-control"
          }
        }
      }
    ]
  })

  depends_on = [aws_s3_bucket_public_access_block.data_lake_logs_public_access]
}