
output "data_lake_bucket_name" {
  description = "Main data lake bucket name"
  value       = aws_s3_bucket.data_lake_main.id
}

output "data_lake_bucket_arn" {
  description = "Main data lake bucket ARN — needed for IAM policies"
  value       = aws_s3_bucket.data_lake_main.arn
}

output "logs_bucket_name" {
  description = "Logs bucket name"
  value       = aws_s3_bucket.data_lake_logs.id
}

output "cloudtrail_arn" {
  description = "CloudTrail ARN"
  value       = aws_cloudtrail.data_lake_trail.arn
}

output "data_lake_folders" {
  description = "Folder structure created in data lake"
  value = [
    "s3://${aws_s3_bucket.data_lake_main.id}/raw/",
    "s3://${aws_s3_bucket.data_lake_main.id}/processed/",
    "s3://${aws_s3_bucket.data_lake_main.id}/curated/",
    "s3://${aws_s3_bucket.data_lake_main.id}/temp/",
    "s3://${aws_s3_bucket.data_lake_main.id}/archive/"
  ]
}