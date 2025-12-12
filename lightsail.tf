locals {
  user_data = templatefile("${path.module}/templates/setup.sh", {
    aws_region            = var.aws_region
    ssm_access_key        = aws_iam_access_key.ghost_ssm_reader.id
    ssm_secret_key        = aws_iam_access_key.ghost_ssm_reader.secret
    ghost_domain          = var.ghost_domain
    umami_domain          = var.umami_domain
    compose_file          = file("${path.module}/templates/compose.yaml")
    mail_to               = var.admin_email
    r2_bucket_name        = cloudflare_r2_bucket.media.name
    backup_bucket         = "${var.ghost_domain}-backups"
  })
}

data "cloudflare_ip_ranges" "cloudflare" {}

resource "aws_lightsail_static_ip" "ghost" {
  name = "ghost-ip"
}

resource "aws_lightsail_key_pair" "ghost" {
  name = "ghost-key"
}

resource "aws_lightsail_static_ip_attachment" "ghost" {
  instance_name  = aws_lightsail_instance.ghost.name
  static_ip_name = aws_lightsail_static_ip.ghost.name
}

resource "aws_lightsail_instance" "ghost" {
  name              = "ghost-blog"
  availability_zone = "${var.aws_region}a"
  blueprint_id      = "ubuntu_24_04"
  bundle_id         = var.instance_size
  key_pair_name     = aws_lightsail_key_pair.ghost.name

  user_data = local.user_data

  add_on {
    type          = "AutoSnapshot"
    snapshot_time = "02:00"
    status        = "Enabled"
  }
}

resource "aws_lightsail_instance_public_ports" "ghost" {
  instance_name = aws_lightsail_instance.ghost.name

  port_info {
    protocol          = "tcp"
    from_port         = 22
    to_port           = 22
    cidr_list_aliases = ["lightsail-connect"] # Browser SSH only
  }
}

# Persistent HDD
resource "aws_lightsail_disk" "ghost_data" {
  name              = "ghost-data"
  size_in_gb        = 8
  availability_zone = "${var.aws_region}a"
}

resource "aws_lightsail_disk_attachment" "ghost_data" {
  disk_name     = aws_lightsail_disk.ghost_data.name
  instance_name = aws_lightsail_instance.ghost.name
  disk_path     = "/dev/xvdf"

  # attachment is linked to the lightsail instance name, which doesn't change, so force it
  lifecycle {
    replace_triggered_by = [
      aws_lightsail_instance.ghost
    ]
  }
}
