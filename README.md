# SecureCloud-LandingZone · AWS Multi-Account Governance with Terraform

[![iac-validate](https://github.com/danntata/secure-cloud-landing-zone/actions/workflows/iac-validate.yml/badge.svg)](https://github.com/danntata/secure-cloud-landing-zone/actions/workflows/iac-validate.yml)
![Terraform](https://img.shields.io/badge/Terraform-1.17-7B42BC)
![AWS provider](https://img.shields.io/badge/hashicorp%2Faws-6.x-FF9900)
![Checkov](https://img.shields.io/badge/Checkov-204%20passed%20%C2%B7%200%20failed-brightgreen)
![Tests](https://img.shields.io/badge/terraform%20test-24%20passed-brightgreen)

A secure-by-default AWS **landing zone** written as reusable Terraform
modules: an AWS Organization with an OU hierarchy, dedicated Security /
Log Archive / Audit accounts, SCP guardrails, an organization-wide CloudTrail
into an immutable, KMS-encrypted log archive, an AWS Config aggregator with
organization rules, CIS-benchmark alarms, least-privilege IAM roles, and
cost/health monitoring.

> **Professional context:** I design and operate cloud security controls in a
> regulated financial-services environment. This repository is an independent
> lab rebuild of those patterns. It contains no employer code, account IDs or
> configuration, and all IDs and emails are placeholders.

---

## Problem statement

A single AWS account with admin users doesn't scale and can't be audited:
one compromised credential reaches everything, logs can be switched off by
the people they're meant to watch, and nothing stops a team launching
resources in an unapproved region. A landing zone fixes that **structurally**:
- Blast radius is limited by account boundaries.
- Logs are written to an account that workload teams can't touch.
- Preventive guardrails (SCPs) apply before any IAM policy is evaluated.
- Detective controls (Config, CloudTrail alarms) report drift centrally.

## Account hierarchy

```mermaid
flowchart TB
    root(("Organization root<br/>SCPs: protect-security-baseline · deny-root-user"))
    mgmt["🏦 Management account<br/>billing · Organizations · state backend<br/><i>SCPs do not apply here, so no workloads</i>"]
    root --- mgmt
    root --> sec["📁 Security OU<br/>SCP: deny-iam-access-keys"]
    root --> wl["📁 Workloads OU<br/>SCPs: deny-iam-access-keys · deny-ec2-unapproved-regions"]
    root --> sus["📁 Suspended OU"]
    sec --> secacct["🛡️ Security account<br/>CloudTrail delegated admin<br/>org trail → CloudWatch Logs<br/>CIS alarms → SNS"]
    sec --> logacct["🗄️ Log Archive account<br/>central S3: KMS · versioning · Object Lock<br/>TLS-only · deny-delete"]
    sec --> audacct["🔍 Audit account<br/>Config delegated admin<br/>org Config aggregator + 9 org rules"]
    wl --> prod["📁 Prod OU"] --> prdacct["⚙️ workload-prod"]
    wl --> np["📁 NonProd OU"] --> devacct["⚙️ workload-dev"]
```

### Data flow of the audit trail

```mermaid
flowchart LR
    A[API calls in every account and region] --> CT[Organization CloudTrail<br/>security account]
    CT -->|SSE-KMS, digest files| S3[(Log Archive S3<br/>Object Lock · versioned)]
    CT --> CWL[CloudWatch Logs] --> MF[7 CIS metric filters] --> AL[Alarms] --> SNS[[SNS → security team]]
    CFG[AWS Config recorders] --> S3
    CFG --> AGG[Config aggregator<br/>audit account]
```

## What's implemented

| Area | Implementation | Module |
|---|---|---|
| **State management** | S3 backend (versioned, SSE-KMS, TLS-only, `prevent_destroy`) with S3-native locking (`use_lockfile`). A DynamoDB lock table is created for older Terraform. | [`bootstrap/`](bootstrap) |
| **Organization** | ALL-features org, nested OUs, 5 member accounts, delegated admins for CloudTrail and Config. `close_on_deletion = false` | [`modules/organization`](modules/organization) |
| **SCP guardrails** | `ec2:RunInstances` only in **us-east-1**. **No `iam:CreateAccessKey`** for non-admin roles. CloudTrail/Config/Access Analyzer can't be disabled. Member root users denied. No leaving the org. | [`policies/scp/`](policies/scp) |
| **Centralised logging** | Org trail: **multi-region, include global services, log-file validation**, KMS, streamed to **CloudWatch Logs** | [`modules/org-cloudtrail`](modules/org-cloudtrail) |
| **Log archive** | S3 with **versioning**, SSE-KMS CMK (rotation on), Object Lock (GOVERNANCE), lifecycle to Glacier, ~7-year retention, access logging, *every Allow scoped by `aws:SourceArn`/`aws:SourceOrgID`* | [`modules/log-archive`](modules/log-archive) |
| **Detective controls** | Org Config aggregator (all regions) and 9 org-wide managed rules: root MFA, key rotation, public S3, SSH, EBS encryption… | [`modules/config-aggregator`](modules/config-aggregator), [`config-recorder`](modules/config-recorder) |
| **CIS alarms** | Root usage, unauthorized API calls, console login without MFA, IAM policy changes, CloudTrail changes, SCP changes, SG changes → KMS-encrypted SNS | [`modules/org-cloudtrail`](modules/org-cloudtrail) |
| **Least-privilege IAM** | `LZ-Auditor` (SecurityAudit + ViewOnly: **metadata, not data**). `LZ-NetworkAdmin` (**only** `ec2:CreateVpc` + `ec2:CreateSecurityGroup`, region-locked, tag-on-create). MFA-required trust, 1-hour sessions, CIS password policy, Access Analyzer | [`modules/iam-baseline`](modules/iam-baseline) |
| **Monitoring & budgets** | CloudWatch dashboard (CPU, Network In/Out, ALB 5xx error rate, Lambda errors), 5xx-rate alarm, **AWS Budgets alert at 80% actual and 100% forecast → SNS** | [`modules/monitoring`](modules/monitoring) |

## Evidence: validated without an AWS account

Everything is verified **offline** with Terraform's native test framework and
a **mocked AWS provider** (`mock_provider`). The full landing zone is planned
and applied in memory across four mocked accounts, and assertions check the
security properties: bucket encrypted, trail multi-region, NetworkAdmin
limited to exactly two actions, and so on.

| Check | Result | Evidence |
|---|---|---|
| `terraform fmt -check` | ✅ clean | CI log |
| `terraform validate` (4 roots + 7 modules) | ✅ 11/11 valid | [`evidence/terraform-validate.txt`](evidence/terraform-validate.txt) |
| `terraform test` (mocked provider) | ✅ **24 passed**, 0 failed | [`evidence/terraform-test.txt`](evidence/terraform-test.txt) |
| Full landing zone mock plan/apply | ✅ every resource across 4 accounts | [`evidence/landing-zone-mock-apply.txt`](evidence/landing-zone-mock-apply.txt) |
| TFLint (terraform + AWS rulesets) | ✅ 0 issues | [`evidence/tflint.txt`](evidence/tflint.txt) |
| Checkov | ✅ **204 passed, 0 failed**, 10 justified skips | [`evidence/checkov.txt`](evidence/checkov.txt), [`checkov.sarif`](evidence/checkov.sarif) |
| Conftest / OPA on SCPs | ✅ 24 policy checks + 4 policy unit tests | [`evidence/conftest.txt`](evidence/conftest.txt) |

Each Checkov skip carries an inline justification (`#checkov:skip=ID:reason`).
For example, S3 server-access-log target buckets *must* use SSE-S3, because
AWS doesn't support KMS there.

**Reproduce everything locally** (needs only Docker):
```bash
bash scripts/validate.sh
```

## How to deploy (real AWS)

> ⚠️ Creates real AWS accounts and billable resources. All values in the `*.example` files are placeholders.

```bash
# 0. Bootstrap the state backend (management account, local state)
cd bootstrap && terraform init && terraform apply -var state_bucket_name=<unique-name>

# 1. Stage 1: create the organization, OUs, accounts and SCPs
cd ../environments/organization
cp terraform.tfvars.example terraform.tfvars && cp backend.hcl.example backend.hcl   # edit both
terraform init -backend-config=backend.hcl
terraform apply -target=module.organization

# 2. Stage 2: copy the new account IDs (terraform output account_ids) into terraform.tfvars, then
terraform apply -target=module.log_archive        # bucket + CMK first: the trail needs them
terraform apply                                   # trail, Config, alarms, IAM

# 3. Workload baselines
cd ../dev  && terraform init -backend-config=../organization/backend.hcl && terraform apply
cd ../prod && terraform init -backend-config=../organization/backend.hcl && terraform apply
```

`-target` is used here **only** for the bootstrap ordering that Terraform
can't infer. Member-account providers need account IDs that exist only after
stage 1. Routine changes are plain `terraform apply`.

## Repository layout

```
bootstrap/                 S3 + KMS (+ DynamoDB) remote-state backend
modules/
  organization/            org, OUs, accounts, SCP attachments, delegated admins
  log-archive/             central immutable log bucket + CMK
  org-cloudtrail/          org trail, CloudWatch Logs, CIS alarms, SNS
  config-recorder/         per-account AWS Config recorder
  config-aggregator/       org aggregator + org-wide Config rules
  iam-baseline/            password policy, Access Analyzer, least-privilege roles
  monitoring/              dashboard, alarms, AWS Budgets → SNS
  */tests/*.tftest.hcl     offline tests with mocked AWS provider
environments/
  organization/            core landing zone (4 provider aliases)
  dev/  prod/              workload account baselines
policies/scp/              SCP JSON guardrails
policy-tests/              OPA/Rego rules + unit tests for the SCPs
scripts/validate.sh        the full offline validation pipeline
evidence/                  generated outputs of validate.sh
```

## Key takeaways

- **SCPs never apply to the management account.** That's why it runs no workloads. SCPs can attach to the root, an OU or an individual account, and are inherited downward. I attach at OU level so accounts pick up guardrails just by being moved.
- **SCPs are a ceiling, not a grant.** An SCP allowing `s3:*` grants nothing. IAM still has to allow the action. That's why every SCP here is a deny list, with a break-glass exception tested by policy-as-code so it can never be removed by accident.
- **Every service-principal Allow needs a condition.** `aws:SourceArn` / `aws:SourceOrgID` on the bucket and key policies prevents the *confused-deputy* problem, where another AWS customer's trail writes into your bucket.
- **Log integrity is layered:** separate account, deny-delete bucket policy, Object Lock, versioning, KMS, and CloudTrail digest files (`enable_log_file_validation`).
- **"Read-only" isn't least privilege.** AWS `ReadOnlyAccess` can read S3 objects and DynamoDB items. Auditors get `SecurityAudit` + `ViewOnlyAccess` (metadata only).
- **DynamoDB state locking is deprecated** since Terraform 1.11 in favour of S3-native `use_lockfile`. I kept the table optional for older pipelines.
- **You can test IaC without a cloud account.** `terraform test` with `mock_provider` caught a real bug during development: an output that used a computed attribute instead of the configured bucket name.

See [docs/DESIGN-DECISIONS.md](docs/DESIGN-DECISIONS.md) for trade-offs.

## License

MIT
