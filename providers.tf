provider "aws" {
  region = var.region

  # Every resource gets these tags automatically — makes Cost Explorer,
  # Resource Groups and incident triage ("who owns this?") trivial.
  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
      Repo        = "aws-ha-infra"
    }
  }
}
