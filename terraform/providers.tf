terraform {
  required_version = ">= 1.6.0"

  required_providers {
    kind = {
      source  = "tehcyx/kind"
      version = "~> 0.4"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.29"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.13"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
  }

  # Descomenta para usar backend remoto (S3, GCS, etc.)
  # backend "s3" {
  #   bucket = "my-terraform-state"
  #   key    = "devops-platform/terraform.tfstate"
  #   region = "eu-west-1"
  # }
}
