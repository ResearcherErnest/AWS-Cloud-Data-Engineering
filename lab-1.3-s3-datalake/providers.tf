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
      Lab         = "1.3"
      Environment = "lab"
      ManagedBy   = "terraform"
      Owner       = "DataEngineerKwisangaErnest"
      CostCenter  = "Training"
      Purpose     = "DataLake"
    }
  }
}
