# Offsite copy of the CNPG barman bucket; mirrored by
# cluster/apps/database-system/b2-mirror.yaml.
resource "b2_bucket" "postgres_backups" {
  bucket_name = "postgres-backups-${random_pet.bucket_name.id}"
  bucket_type = "allPrivate"
  # rclone hides what the mirror removes; purge those versions after 30 days.
  lifecycle_rules {
    file_name_prefix             = ""
    days_from_hiding_to_deleting = 30
  }
}

resource "b2_application_key" "postgres_backups" {
  # No deleteFiles: the key can hide files but never purge history.
  capabilities = ["listBuckets", "listFiles", "readFiles", "writeFiles"]
  bucket_id    = b2_bucket.postgres_backups.id
  key_name     = "postgres-backups-${random_pet.bucket_name.id}"
}

resource "kubernetes_secret" "postgres_backup_b2" {
  metadata {
    name      = "postgres-backup-b2"
    namespace = "database-system"
  }
  data = {
    RCLONE_CONFIG_B2_ACCOUNT = b2_application_key.postgres_backups.application_key_id
    RCLONE_CONFIG_B2_KEY     = b2_application_key.postgres_backups.application_key
    B2_BUCKET                = b2_bucket.postgres_backups.bucket_name
  }
}
