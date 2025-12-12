data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# Backup bucket
module "s3_bucket_backup" {
  source  = "git::https://github.com/terraform-aws-modules/terraform-aws-s3-bucket?ref=3170c8beeb346b53c10a3ac2164e637ed161f828"

  bucket = "${var.ghost_domain}-backups"

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true

  versioning = {
    enabled = true
  }

  server_side_encryption_configuration = {
    rule = {
      apply_server_side_encryption_by_default = {
        sse_algorithm     = "aws:kms"
        kms_master_key_id = var.s3_kms_key_id
      }
    }
  }

  lifecycle_rule = [
    {
      id      = "expire-old-backups"
      enabled = true

      expiration = {
        days = 30
      }

      noncurrent_version_expiration = {
        noncurrent_days = 7
      }
    }
  ]

  replication_configuration = {
    role = aws_iam_role.replication.arn

    rules = [
      {
        id     = "replicate-all"
        status = "Enabled"

        source_selection_criteria = {
          sse_kms_encrypted_objects = {
            enabled = true
          }
        }

        delete_marker_replication = false

        destination = {
          bucket        = module.s3_bucket_backup_replica.s3_bucket_arn
          storage_class = "STANDARD_IA"

          encryption_configuration = {
            replica_kms_key_id = aws_kms_key.replica.arn
          }
        }
      }
    ]
  }
}

# Backup replica bucket
module "s3_bucket_backup_replica" {
  source = "git::https://github.com/terraform-aws-modules/terraform-aws-s3-bucket?ref=3170c8beeb346b53c10a3ac2164e637ed161f828"

  providers = {
    aws = aws.replica
  }

  bucket = "${var.ghost_domain}-backups-replica"

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true

  versioning = {
    enabled = true
  }

  lifecycle_rule = [
    {
      id      = "expire-old-backups"
      enabled = true

      expiration = {
        days = 30
      }

      noncurrent_version_expiration = {
        noncurrent_days = 7
      }
    }
  ]

  server_side_encryption_configuration = {
    rule = {
      apply_server_side_encryption_by_default = {
        sse_algorithm     = "aws:kms"
        kms_master_key_id = aws_kms_key.replica.arn
      }
    }
  }
}

resource "aws_iam_role" "replication" {
  name = "s3-bucket-replication-${var.ghost_domain}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "s3.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_policy" "replication" {
  name = "s3-bucket-replication-${var.ghost_domain}"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # Allow reading source bucket configuration
        Action = [
          "s3:GetReplicationConfiguration",
          "s3:ListBucket"
        ]
        Effect = "Allow"
        Resource = [
          module.s3_bucket_backup.s3_bucket_arn
        ]
      },
      {
        # Allow reading source objects
        Action = [
          "s3:GetObjectVersionForReplication",
          "s3:GetObjectVersionAcl",
          "s3:GetObjectVersionTagging"
        ]
        Effect = "Allow"
        Resource = [
          "${module.s3_bucket_backup.s3_bucket_arn}/*"
        ]
      },
      {
        # Allow writing to destination bucket
        Action = [
          "s3:ReplicateObject",
          "s3:ReplicateDelete",
          "s3:ReplicateTags"
        ]
        Effect = "Allow"
        Resource = [
          "${module.s3_bucket_backup_replica.s3_bucket_arn}/*"
        ]
      },
      # 3. KMS Decrypt (Source Key)
      {
        Action = ["kms:Decrypt"]
        Effect = "Allow"
        Condition = {
          StringLike = {
            "kms:ViaService"                   = "s3.${data.aws_region.current.name}.amazonaws.com"
            "kms:EncryptionContext:aws:s3:arn" = [module.s3_bucket_backup.s3_bucket_arn]
          }
        }
        Resource = [
          "arn:aws:kms:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:key/${var.s3_kms_key_id}"
        ]
      },
      # KMS Encrypt (Destination Key)
      {
        Action = ["kms:Encrypt"]
        Effect = "Allow"
        Condition = {
          StringLike = {
            "kms:ViaService"                   = "s3.eu-west-1.amazonaws.com" # Hardcoded to your replica region
            "kms:EncryptionContext:aws:s3:arn" = [module.s3_bucket_backup_replica.s3_bucket_arn]
          }
        }
        Resource = [
          aws_kms_key.replica.arn
        ]
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "replication" {
  role       = aws_iam_role.replication.name
  policy_arn = aws_iam_policy.replication.arn
}

resource "aws_kms_key" "replica" {
  provider                = aws.replica
  description             = "KMS key for S3 Backup Replica"
  deletion_window_in_days = 10
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "Enable IAM User Permissions"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action   = "kms:*"
        Resource = "*"
      }
    ]
  })
}

resource "aws_kms_alias" "replica" {
  provider      = aws.replica
  name          = "alias/${replace(var.ghost_domain, ".", "-")}-replica-key"
  target_key_id = aws_kms_key.replica.key_id
}
