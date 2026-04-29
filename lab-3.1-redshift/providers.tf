terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "aws-progressive-labs"
      Lab         = "3.1"
      Environment = "lab"
      ManagedBy   = "terraform"
      Owner       = "DataEngineering"
      CostCenter  = "Training"
    }
  }
}
