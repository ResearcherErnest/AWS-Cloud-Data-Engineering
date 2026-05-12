# Lab 2.2 DataSync — Teardown Guide

> **Goal**: Bring cost to $0 after completing the lab.
> **Primary cost driver**: EC2 t2.micro at ~$0.0116/hr (~$8.40/month if left running).

---

## Priority Teardown Order

| # | Resource | Why first? |
|---|---|---|
| 1 | EC2 Instance | Highest ongoing cost — terminate immediately |
| 2 | DataSync Task | Free to keep, but delete to keep environment clean |
| 3 | DataSync Locations | Must delete task before locations |
| 4 | S3 Objects (CSVs) | Minimal cost, but good hygiene |
| 5 | IAM Roles/Profiles | Free, but clean up anyway |
| 6 | CloudWatch/SNS | Free resources |

---

## Option A: Full Terraform Destroy (Recommended)

Destroys all Terraform-managed resources in one command:

```bash
cd lab-2.2-datasync
terraform destroy -auto-approve
```

Expected output confirms destruction of:
- `aws_instance.datasync_test_server`
- `aws_datasync_task.raw_to_processed`
- `aws_datasync_location_s3.source`
- `aws_datasync_location_s3.destination`
- `aws_s3_object.customer_master` + `sales_history` + `transaction_log`
- `aws_iam_role.datasync_s3` + policy attachment + instance profile
- `aws_cloudwatch_log_group.datasync`
- `aws_cloudwatch_metric_alarm.datasync_failure`
- `aws_sns_topic.datasync_notifications`
- `aws_sns_topic_subscription.email_alert` (if email was set)

---

## Option B: Keep DataSync, Destroy Only EC2

If you want to keep the DataSync task running on schedule but eliminate the EC2 cost:

```bash
# Remove EC2 from state management and destroy it separately
terraform destroy -target=aws_instance.datasync_test_server -auto-approve
terraform destroy -target=aws_iam_instance_profile.datasync_agent -auto-approve
```

Cost after: **~$0.025/day** (DataSync daily run only, S3 negligible).

---

## Option C: Manual Console Teardown

If Terraform state is lost, clean up manually in this order:

1. **EC2** → Instances → Select `datasync-test-server` → Instance State → **Terminate**
2. **DataSync** → Tasks → Select task → **Delete**
3. **DataSync** → Locations → Delete both locations
4. **S3** → `data-lake-prod-<ACCOUNT_ID>` → `raw/` → Delete CSVs
5. **IAM** → Roles → Delete `aws-progressive-labs-datasync-s3-role`
6. **CloudWatch** → Alarms → Delete `aws-progressive-labs-datasync-task-failure`
7. **CloudWatch** → Log Groups → Delete `/aws/datasync/aws-progressive-labs`
8. **SNS** → Topics → Delete `aws-progressive-labs-datasync-alerts`

---

## Cost Verification

Run after teardown to confirm $0 billing:

```bash
aws ce get-cost-and-usage \
  --time-period Start=$(powershell -Command "Get-Date -Format yyyy-MM-dd"),End=$(powershell -Command "(Get-Date).AddDays(1).ToString('yyyy-MM-dd')") \
  --granularity DAILY \
  --metrics BlendedCost \
  --filter '{"Dimensions":{"Key":"SERVICE","Values":["Amazon DataSync","Amazon EC2"]}}'
```

Or check the **AWS Billing Dashboard** → Cost Explorer → filter by today's date.

---

## What's Safe to Keep

| Resource | Monthly cost | Keep? |
|---|---|---|
| DataSync task (no runs) | $0.00 | Optional |
| S3 CSVs (~10 KB) | < $0.01 | Optional |
| CloudWatch log group | $0.00 (7-day TTL) | Optional |
| SNS topic (no publishes) | $0.00 | Optional |
| **EC2 t2.micro** | **~$8.40** | **TERMINATE** |

---

## Teardown Checklist

- [ ] `terraform destroy` completed successfully
- [ ] EC2 instance no longer listed as "Running" in console
- [ ] DataSync task deleted (or confirmed status = "Deleted")
- [ ] S3 `raw/` CSVs removed (if desired)
- [ ] Cost verified at $0 in AWS Billing
- [ ] Record teardown date in `docs/Lab_2_2_DataSync.txt` Section 9
