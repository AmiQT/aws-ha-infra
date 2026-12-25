# Runbook 04 — RDS connectivity & performance

**Alarms:** `aws-ha-dev-rds-cpu`, `aws-ha-dev-rds-free-storage`, `aws-ha-dev-rds-freeable-memory`
**Symptom:** `/ready` returns `{"db_reachable": false}` or queries are slow.

## A. Can't connect
Work outward from the instance:
```bash
aws ssm start-session --target <instance-id>
source /etc/aws-ha/app.env 2>/dev/null || sudo cat /etc/aws-ha/app.env
getent hosts "$DB_HOST"                                    # 1. DNS resolves to a 10.20.2x.x private IP?
timeout 3 bash -c "</dev/tcp/$DB_HOST/5432" && echo OPEN   # 2. TCP path open?
```
| Result | Cause | Fix |
| :-- | :-- | :-- |
| DNS fails | VPC DNS hostnames/support off | `enable_dns_hostnames = true` on VPC |
| TCP times out | SG chain broken | DB SG must allow 5432 **from app SG**; app SG must allow egress 5432 **to DB SG** |
| TCP open, auth fails | Wrong/rotated password | Re-read secret (below) |
| `no pg_hba.conf entry ... no encryption` | Client not using TLS | `rds.force_ssl = 1` — use `sslmode=require` |

Fetch current credentials (RDS rotates the managed secret):
```bash
aws secretsmanager get-secret-value --secret-id "$DB_SECRET_ARN" --query SecretString --output text
```

## B. Slow / high CPU
1. Slow queries are logged (`log_min_duration_statement = 500ms`) and exported to CloudWatch:
   ```bash
   aws logs tail /aws/rds/instance/aws-ha-dev-postgres/postgresql --since 30m | grep duration
   ```
2. Check `DatabaseConnections` on the dashboard — a spike usually means connection leaks or no pooling.
3. `FreeableMemory` low + CPU high on `db.t4g.micro` → scale the instance class.

## C. Storage running out
Storage autoscaling grows to `max_allocated_storage` (50 GiB). If the alarm fires anyway, raise that ceiling and investigate growth (table bloat, logs).

## D. Recovery options
| Scenario | Action |
| :-- | :-- |
| Bad data / accidental delete | **Point-in-time restore** to a new instance (retention: 7 days) |
| AZ failure | With `db_multi_az = true`, automatic failover (~60–120s); endpoint DNS stays the same |
| Need to test failover | `aws rds reboot-db-instance --db-instance-identifier aws-ha-dev-postgres --force-failover` (Multi-AZ only) |
