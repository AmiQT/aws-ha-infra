# Runbook 02 — ALB returning 5xx

**Alarms:** `aws-ha-dev-alb-5xx`, `aws-ha-dev-target-5xx`

## 1. Who generated the 5xx?
| Metric rising | Source | Typical code |
| :-- | :-- | :-- |
| `HTTPCode_ELB_5XX_Count` | The load balancer | **503** no healthy targets · **502** bad/closed response from target · **504** target timed out |
| `HTTPCode_Target_5XX_Count` | Your application | 500 from app code |

## 2. ELB-generated
- **503** → zero healthy targets. Go to [Runbook 01](01-unhealthy-targets.md).
- **502** → target closed the connection or sent a malformed response. Check the app log for crashes/restarts:
  ```bash
  aws logs tail /aws-ha-dev/app --since 15m --follow
  ```
- **504** → request took longer than the ALB `idle_timeout` (60s). Check `TargetResponseTime` p95 on the dashboard and DB latency ([Runbook 04](04-rds-connectivity-performance.md)).

## 3. Target-generated
- Check `/ready` from inside an instance — `503 {"db_reachable": false}` means the app can't reach RDS:
  ```bash
  aws ssm start-session --target <instance-id>
  curl -s localhost:8080/ready
  ```
- Correlate with recent changes: was there a launch-template change / instance refresh?
  ```bash
  aws autoscaling describe-instance-refreshes --auto-scaling-group-name aws-ha-dev-asg --max-records 3
  aws autoscaling cancel-instance-refresh     --auto-scaling-group-name aws-ha-dev-asg   # roll back stops here
  ```

## 4. Close out
Write down: start time, blast radius (% of requests), root cause, fix, and the follow-up action that prevents recurrence.
