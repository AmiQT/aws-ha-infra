# Runbook 03 — High CPU / scaling not keeping up

**Alarms:** `aws-ha-dev-asg-cpu-saturated` (avg CPU > 85% for 10 min), `aws-ha-dev-asg-memory-high` (avg memory > 85% for 5 min)

Target-tracking keeps CPU near `cpu_target_utilization` (default 50%). If this alarm fires, scaling has **failed or hit `max_size`**.

## 1. Is the ASG at max?
```bash
aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names aws-ha-dev-asg \
  --query 'AutoScalingGroups[0].[MinSize,DesiredCapacity,MaxSize,length(Instances)]'
```
- **Desired == Max** → raise `asg_max_size` in tfvars and `terraform apply`, or scale up instance type.

## 2. Did scale-out fail?
```bash
aws autoscaling describe-scaling-activities --auto-scaling-group-name aws-ha-dev-asg --max-items 10 \
  --query 'Activities[].[StartTime,StatusCode,StatusMessage]' --output table
```
Common `StatusMessage` causes:
- `InsufficientInstanceCapacity` → AZ out of that instance type; add a 3rd AZ (`az_count = 3`) or another instance type.
- `VcpuLimitExceeded` → request a Service Quotas increase for On-Demand vCPUs.
- Launch template / IAM errors → fix and run an instance refresh.

## 3. Is it really load?
Check `RequestCount` on the dashboard. High CPU with **flat** request count = a runaway process, not traffic:
```bash
aws ssm start-session --target <instance-id>
top -b -n 1 | head -20
```

## 4. Credit exhaustion (t3 instances)
Burstable instances throttle to baseline when credits run out:
```bash
aws cloudwatch get-metric-statistics --namespace AWS/EC2 --metric-name CPUCreditBalance \
  --dimensions Name=AutoScalingGroupName,Value=aws-ha-dev-asg \
  --start-time $(date -u -d '-3 hours' +%FT%TZ) --end-time $(date -u +%FT%TZ) --period 300 --statistics Minimum
```
Balance near 0 → move to `t3.small`/`m7i` or enable unlimited credit mode.

## 5. Memory pressure (`aws-ha-dev-asg-memory-high`)
Check available RAM and top memory consumers via SSM:
```bash
aws ssm start-session --target <instance-id>
free -m && ps aux --sort=-%mem | head -10
```
