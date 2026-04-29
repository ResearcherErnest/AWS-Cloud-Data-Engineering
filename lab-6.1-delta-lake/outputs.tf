output "emr_cluster_id"       { value = aws_emr_cluster.delta_lake.id }
output "emr_master_public_dns" { value = aws_emr_cluster.delta_lake.master_public_dns }
output "delta_table_path"      { value = local.delta_table_path }
