module "iam" {
  source       = "../modules/iam"
  project_name = var.project_name
}

import {
  to = module.iam.aws_iam_policy.datalake_bucket_access
  id = "arn:aws:iam::683620639942:policy/DataLakeBucketAccessPolicy"
}
