############################################################
# Envelope encryption for Kubernetes Secrets (stored in etcd).
# Without this, secrets are encrypted only with an AWS-owned key.
############################################################
resource "aws_kms_key" "secrets" {
  description             = "${local.name} - Kubernetes secrets envelope encryption"
  enable_key_rotation     = true
  deletion_window_in_days = var.kms_deletion_window_days
}

resource "aws_kms_alias" "secrets" {
  name          = "alias/${local.name}-secrets"
  target_key_id = aws_kms_key.secrets.key_id
}
