data "aws_caller_identity" "current" {}

data "aws_kms_key" "ssm_key" {
  key_id = var.kms_key_id
}

data "aws_kms_key" "backup_key" {
  key_id = var.s3_kms_key_id
}

resource "aws_iam_user" "ghost_instance_user" {
  #checkov:skip=CKV_AWS_273:Service account requires IAM user with access keys
  name = "ghost-instance-user"
}

resource "aws_iam_access_key" "ghost_ssm_reader" {
  user = aws_iam_user.ghost_instance_user.name
}

resource "aws_iam_group" "ghost_instance_group" {
  name = "ghost-instance-group"
}

resource "aws_iam_policy" "ghost_instance_policy" {
  name        = "ghost-instance-policy"
  description = "Allows Ghost instance to read SSM secrets and write S3 backups"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ssm:GetParameter", "ssm:GetParameters"]
        Resource = "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/ghost/*",
        Condition = {
          Bool = {
              "aws:SecureTransport" = "true"
          }
        }
      },
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = "${module.s3_bucket_backup.s3_bucket_arn}/*"
      },
      # SSM KMS Key Access
      {
        Effect = "Allow"
        Action = [
          "kms:GenerateDataKey",
          "kms:Decrypt"
        ]
        Resource = data.aws_kms_key.ssm_key.arn
      },
      # Backup S3 KMS Key Access
      {
        Effect = "Allow"
        Action = [
          "kms:GenerateDataKey",
          "kms:Decrypt"
        ]
        Resource = data.aws_kms_key.backup_key.arn
      }
    ]
  })
}

resource "aws_iam_group_policy_attachment" "ghost_attach" {
  group      = aws_iam_group.ghost_instance_group.name
  policy_arn = aws_iam_policy.ghost_instance_policy.arn
}

resource "aws_iam_user_group_membership" "ghost_membership" {
  user = aws_iam_user.ghost_instance_user.name

  groups = [
    aws_iam_group.ghost_instance_group.name,
  ]
}
