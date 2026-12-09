# Design decisions

### DD-01: Terraform modules instead of Control Tower
**Decision:** Build the landing zone directly with the Organizations, CloudTrail and Config APIs in Terraform.
**Why:** Every guardrail is visible, reviewable and testable as code. Control Tower is a good managed option, but it hides much of this behind a console workflow and its own drift model.
**Trade-off:** I own the upgrades, and there's no Account Factory UI. In an enterprise I'd evaluate Control Tower + AFT against this.

### DD-02: Dedicated Security, Log Archive and Audit accounts
**Decision:** The trail is administered from Security, logs land in Log Archive, and compliance is viewed from Audit, with delegated administrators for CloudTrail (Security) and Config (Audit).
**Why:** Segregation of duties (ISO 27001 A.5.3). People who can change the trail can't delete the logs, and auditors get a read-only aggregated view without admin rights anywhere. The management account stays minimal, because SCPs can't restrict it.

### DD-03: SCPs as deny lists with a break-glass exception
**Decision:** Keep AWS's default `FullAWSAccess` and add targeted **Deny** SCPs. Every broad deny exempts `LZ-BreakGlass` and `LZ-PlatformAdmin` through `ArnNotLike aws:PrincipalArn`.
**Why:** Allow-list SCPs are brittle, because every new service needs an SCP change. Deny lists express the actual prohibitions. The OPA policy (`policy-tests/scp.rego`) blocks any SCP that denies `*` without a condition, which is the classic org-wide lockout.
**Trade-off:** The exception roles become high-value targets. They need MFA, alerting on use and strict trust policies.

### DD-04: Region guardrail scoped to `ec2:RunInstances`
**Decision:** As specified, deny launching instances outside us-east-1.
**Why:** It's a precise example of a cost/data-residency guardrail. A full region lockdown would use a `NotAction` list of global services (IAM, Organizations, CloudFront, Route 53, Support…) and is the natural next step.

### DD-05: Two-stage deploy with `-target`
**Decision:** Stage 1 creates the org and accounts. Stage 2 configures them.
**Why:** Provider blocks for member accounts need account IDs at plan time, and those don't exist until stage 1. Here `-target` is a documented, tested (`stage1_organization_only`) bootstrap step, not a habit.

### DD-06: S3-native state locking, DynamoDB optional
**Decision:** `use_lockfile = true`, with the DynamoDB table behind a flag.
**Why:** Terraform 1.10 added S3 conditional-write locking and 1.11 deprecated DynamoDB locking. Keeping the table lets older pipelines migrate gradually.

### DD-07: Offline verification with `terraform test` + `mock_provider`
**Decision:** Assert security properties on a mocked plan/apply instead of deploying to LocalStack or a sandbox.
**Why:** No credentials in CI, a run takes seconds, and the tests assert *intent* (for example, "NetworkAdmin can create exactly VPCs and SGs"), not just syntax. LocalStack's free tier doesn't cover Organizations.
**Trade-off:** Mocks don't prove AWS accepts the API calls, such as KMS key-policy validation. The full answer is a `terraform plan` in a sandbox org before production.

### DD-08: Auditor gets metadata, not data
**Decision:** `SecurityAudit` + `ViewOnlyAccess` instead of `ReadOnlyAccess`.
**Why:** `ReadOnlyAccess` includes `s3:GetObject`, `dynamodb:GetItem`, `secretsmanager:DescribeSecret` and more, so an audit role could read customer data. Auditors need to see *how* things are configured, not the data itself.

### DD-09: Accepted Checkov findings
| Check | Resource | Reason |
|---|---|---|
| CKV_AWS_144 | log, access-log and state buckets | Cross-region replication is a production DR enhancement; integrity is covered by Object Lock + versioning |
| CKV2_AWS_62 | buckets | No event-notification consumer yet (SIEM ingestion would add one) |
| CKV_AWS_145 | access-log bucket | AWS requires SSE-S3 on server-access-log targets |
| CKV_AWS_18 | access-log bucket, state bucket | Can't log a bucket to itself; state access is audited by CloudTrail |
| CKV_AWS_252 | org trail | Per-file SNS notifications are noise; CIS metric-filter alarms do the alerting |
