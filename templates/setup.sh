#!/bin/bash
set -e

# We look for nvme1n1 (newer Nitro instances) OR xvdf (older Xen instances)
TARGET_DISK=""

echo "Looking for attached storage..."

# Loop for up to 60 seconds waiting for the disk to attach
for i in $(seq 1 30); do
  if [ -b "/dev/nvme1n1" ]; then
    TARGET_DISK="/dev/nvme1n1"
    break
  elif [ -b "/dev/xvdf" ]; then
    TARGET_DISK="/dev/xvdf"
    break
  fi
  echo "Waiting for disk attachment... ($i/30)"
  sleep 2
done

if [ -z "$TARGET_DISK" ]; then
  echo "ERROR: Disk never attached. Exiting."
  exit 1
fi

echo "Disk found at: $TARGET_DISK"

# Check if disk has a filesystem (returns error if raw/empty)
if ! blkid "$TARGET_DISK"; then
  echo "Disk is empty. Formatting to ext4..."
  mkfs.ext4 "$TARGET_DISK"
fi

# Mount
mkdir -p /mnt/data
mount "$TARGET_DISK" /mnt/data

# Add to fstab so it survives reboots
if ! grep -qs "$TARGET_DISK" /etc/fstab; then
    echo "$TARGET_DISK /mnt/data ext4 defaults,nofail 0 2" >> /etc/fstab
fi

# Create directories
mkdir -p /mnt/data/{mysql,postgres,ghost,diun}

# Set directory ownership
chown -R ubuntu:ubuntu /mnt/data
chown -R 999:999 /mnt/data/mysql
chown -R 70:70 /mnt/data/postgres
chown -R 1000:1000 /mnt/data/ghost
chown -R 1000:1000 /mnt/data/diun

# Update system packages
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get upgrade -y
apt-get install -y fail2ban ufw unzip curl

# Firewall
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw --force enable

# Install docker
if ! command -v docker &> /dev/null; then
    curl -fsSL https://get.docker.com | sh
    systemctl enable docker
    apt-get update && apt-get install -y docker-compose-plugin
fi

# Install AWS CLI
if ! command -v aws &> /dev/null; then
    curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
    unzip -o awscliv2.zip
    ./aws/install
    rm -rf aws awscliv2.zip
fi

# Configure AWS CLI
aws configure set aws_access_key_id "${ssm_access_key}"
aws configure set aws_secret_access_key "${ssm_secret_key}"
aws configure set region "${aws_region}"

# Fetch secrets
MYSQL_PASSWORD=$(aws ssm get-parameter --name "/ghost/mysql_password" --with-decryption --query 'Parameter.Value' --output text)
MYSQL_ROOT_PASSWORD=$(aws ssm get-parameter --name "/ghost/mysql_root_password" --with-decryption --query 'Parameter.Value' --output text)
POSTGRES_PASSWORD=$(aws ssm get-parameter --name "/ghost/postgres_password" --with-decryption --query 'Parameter.Value' --output text)
UMAMI_SECRET=$(aws ssm get-parameter --name "/ghost/umami_secret" --with-decryption --query 'Parameter.Value' --output text)
MAIL_USER=$(aws ssm get-parameter --name "/ghost/mail_user" --with-decryption --query 'Parameter.Value' --output text)
MAIL_PASS=$(aws ssm get-parameter --name "/ghost/mail_password" --with-decryption --query 'Parameter.Value' --output text)
R2_ACCESS_KEY=$(aws ssm get-parameter --name "/ghost/r2_access_key" --with-decryption --query 'Parameter.Value' --output text)
R2_SECRET_KEY=$(aws ssm get-parameter --name "/ghost/r2_secret_key" --with-decryption --query 'Parameter.Value' --output text)
TUNNEL_TOKEN=$(aws ssm get-parameter --name "/ghost/tunnel_token" --with-decryption --query 'Parameter.Value' --output text)
CLOUDFLARE_ACCOUNT_ID=$(aws ssm get-parameter --name "/ghost/cloudflare_account_id" --with-decryption --query 'Parameter.Value' --output text)

# Setup Ghost Directory
mkdir -p /opt/ghost

# Write .env
cat > /opt/ghost/.env <<EOF
AWS_REGION=${aws_region}
GHOST_DOMAIN=${ghost_domain}
UMAMI_DOMAIN=${umami_domain}
MYSQL_PASSWORD=$MYSQL_PASSWORD
MYSQL_ROOT_PASSWORD=$MYSQL_ROOT_PASSWORD
POSTGRES_PASSWORD=$POSTGRES_PASSWORD
UMAMI_SECRET=$UMAMI_SECRET
TUNNEL_TOKEN=$TUNNEL_TOKEN
MAIL_USER=$MAIL_USER
MAIL_PASS=$MAIL_PASS
NOTIF_MAIL_TO=${mail_to}
# R2 CONFIG
R2_ACCESS_KEY=$R2_ACCESS_KEY
R2_SECRET_KEY=$R2_SECRET_KEY
R2_BUCKET=${r2_bucket_name}
R2_ACCOUNT_ID=$CLOUDFLARE_ACCOUNT_ID
R2_PUBLIC_DOMAIN=https://media.${ghost_domain}
EOF

chmod 600 /opt/ghost/.env

# Write configs
cat > /opt/ghost/docker-compose.yml <<'COMPOSE'
${compose_file}
COMPOSE

# Clean up
rm -rf ~/.aws

# Start
cd /opt/ghost
docker compose up -d


# Enable auto updates
apt-get install -y unattended-upgrades
cat > /etc/apt/apt.conf.d/20auto-upgrades <<EOF
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
EOF

# Configure Fail2Ban
cat > /etc/fail2ban/jail.local <<EOF
[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 3
bantime = 3600
EOF
systemctl restart fail2ban

# Kernel Hardening (Prevent IP Spoofing & redirects)
cat > /etc/sysctl.d/99-hardening.conf <<EOF
# IP Spoofing protection
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1

# Ignore ICMP redirects
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0

# Ignore source-routed packets
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0

# SYN flood protection
net.ipv4.tcp_syncookies = 1
net.ipv4.tcp_max_syn_backlog = 2048
net.ipv4.tcp_synack_retries = 2

# Ignore ICMP broadcasts
net.ipv4.icmp_echo_ignore_broadcasts = 1

# Log martian packets
net.ipv4.conf.all.log_martians = 1

# Disable IPv6
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
EOF

sysctl -p /etc/sysctl.d/99-hardening.conf

# Create backup script
cat > /opt/ghost/backup.sh <<'BACKUP'
#!/bin/bash
set -euo pipefail

notify_failure() {
    echo "Backup failed at $(date)" | mail -s "Ghost backup failed" "${mail_to}"
}
trap notify_failure ERR

BACKUP_DIR="/tmp/backups"
DATE=$(date +%Y-%m-%d_%H-%M-%S)
S3_BUCKET="${backup_bucket}"

source /opt/ghost/.env

mkdir -p "$BACKUP_DIR"

# MySQL
docker compose -f /opt/ghost/docker-compose.yml exec -T mysql mysqldump \
  -u ghost \
  -p"$MYSQL_PASSWORD" \
  --single-transaction \
  --quick \
  --no-tablespaces \
  ghost | gzip > "$BACKUP_DIR/ghost_$DATE.sql.gz"

# Postgres
docker compose -f /opt/ghost/docker-compose.yml exec -T postgres pg_dump \
  -U umami \
  umami | gzip > "$BACKUP_DIR/umami_$DATE.sql.gz"

# Upload
aws s3 cp "$BACKUP_DIR/ghost_$DATE.sql.gz" "s3://$S3_BUCKET/ghost/"
aws s3 cp "$BACKUP_DIR/umami_$DATE.sql.gz" "s3://$S3_BUCKET/umami/"

# Cleanup
rm -f "$BACKUP_DIR"/*.sql.gz
BACKUP

chmod +x /opt/ghost/backup.sh

# Cron: daily at 3am
echo "0 3 * * * root /opt/ghost/backup.sh >> /var/log/backup.log 2>&1" > /etc/cron.d/ghost-backup

# Logrotate for the backup log
cat > /etc/logrotate.d/ghost-backup <<EOF
/var/log/backup.log {
    weekly
    rotate 4
    compress
    missingok
    notifempty
}
EOF
