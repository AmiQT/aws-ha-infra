# Runbook 01 — Unhealthy targets / instances keep getting replaced

**Alarm:** `aws-ha-dev-unhealthy-hosts`
**Symptoms:** `UnHealthyHostCount > 0`, ASG activity shows instances launched then terminated in a loop, app URL intermittently 502/503.

## 1. Confirm scope
```bash
TG_ARN=$(aws elbv2 describe-target-groups --names aws-ha-dev-tg --query 'TargetGroups[0].TargetGroupArn' --output text)
aws elbv2 describe-target-health --target-group-arn "$TG_ARN" \
  --query 'TargetHealthDescriptions[].[Target.Id,TargetHealth.State,TargetHealth.Reason,TargetHealth.Description]' --output table
```
| Reason | Meaning | Go to |
| :-- | :-- | :-- |
| `Target.Timeout` | ALB can't reach port 8080 | §2 Network |
| `Target.ResponseCodeMismatch` | App answered but not 200 | §3 App |
| `Target.FailedHealthChecks` + new instance | App never came up | §4 Bootstrap |
| `Elb.InitialHealthChecking` | Still in grace period | Wait ~2 min |

## 2. Network path (ALB → app:8080)
- App SG must allow **8080 from the ALB SG** (not from a CIDR).
- ALB SG must have **egress 8080 to the app SG**.
```bash
aws ec2 describe-security-groups --filters Name=group-name,Values=aws-ha-dev-app-sg \
  --query 'SecurityGroups[0].IpPermissions'
```
- Check VPC Flow Logs for `REJECT` on port 8080 (CloudWatch Logs Insights, group `/aws/vpc/aws-ha-dev/flow-logs`):
```
fields @timestamp, srcAddr, dstAddr, dstPort, action
| filter dstPort = 8080 and action = "REJECT"
| sort @timestamp desc | limit 50
```

## 3. App process
Shell in **without SSH**:
```bash
aws ssm start-session --target <instance-id>
sudo systemctl status aws-ha
sudo tail -n 100 /var/log/aws-ha-app.log
curl -s localhost:8080/health
```

## 4. Bootstrap (user-data) failure
```bash
sudo tail -n 200 /var/log/cloud-init-output.log
```
Common causes:
- **`AccessDeniedException` on `secretsmanager:GetSecretValue`** → instance role policy doesn't match the secret ARN (see `modules/compute/main.tf` → `read-db-secret`).
- **Timeout calling AWS APIs / dnf** → app subnet route table has no `0.0.0.0/0 → NAT`, or NAT Gateway is in a failed state.
- Instance terminated before you could look? Logs are also in CloudWatch Logs group `/aws-ha-dev/cloud-init` (if the agent started).

## 5. Disk pressure (`aws-ha-dev-asg-disk-high`)
If root volume usage exceeds 85%, check log growth or temp files via SSM:
```bash
aws ssm start-session --target <instance-id>
df -h / && sudo du -sh /var/log/* | sort -hr | head -10
```

**Tip:** to stop the replace-loop while debugging, temporarily suspend health-check replacement:
```bash
aws autoscaling suspend-processes --auto-scaling-group-name aws-ha-dev-asg --scaling-processes ReplaceUnhealthy
# ...debug...
aws autoscaling resume-processes  --auto-scaling-group-name aws-ha-dev-asg --scaling-processes ReplaceUnhealthy
```
