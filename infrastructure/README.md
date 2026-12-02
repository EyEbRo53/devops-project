# Terraform infrastructure

Member C owns infrastructure applies in this single Terraform root. The AWS
application is deployed. Member E will add `monitoring.tf` to the same root.

## Verified deployment — 2 December 2026

Live application: **https://hassan-devops-url.makes.fyi**.

The public HTTPS ALB serves release `1.0.39` / SHA
`991002be96531c0f02119538e71a2b04f98fa42a`. Both target groups have two healthy
instances across `ap-southeast-2a` and `ap-southeast-2b`, with private IPs only;
both instances are online in SSM. The live smoke test passed frontend/backend
health, URL shortening and the expected HTTP 302 redirect. Browser shortening
also passed. Terraform provisioning and the final CPU-scaling-policy apply
completed successfully.

Both GitHub roles now trust the verified immutable owner/repository subject.
All five workflow variables are configured. The exact CI-scanned images were
[published successfully](https://github.com/laibulous/devops-project/actions/runs/46912478043/job/143588150358)
through OIDC. The
[deployment job](https://github.com/laibulous/devops-project/actions/runs/46912478043/job/143613227402)
also passed: numeric template version 2, successful rolling refresh and smoke
test, with two healthy private instances restored after the rollout.
The AMI `ami-07300d93018670078`, release tag and DNS inputs are pinned in the
ignored local variables. No AWS keys are stored in GitHub or the repository.

Evidence is in `../docs/evidence/C-infrastructure/`: live AWS describe results,
OIDC trust, published image digests, smoke output and a browser screenshot.
E's monitoring resources and demonstrations remain E's integration work.

The initial ALB log-delivery permission error was corrected using AWS's
account/region-scoped source ARN and a service-principal exception to the
transport-context deny. Access logging remains enabled in the private encrypted
buckets. On a new account, the ASG waiter tolerates failed activities while its
AWS service role propagates, but still requires two healthy ELB instances within
20 minutes. Existing healthy resources were preserved during reconciliation.

### Managed hostname and HTTPS

Set `manage_application_dns = true`, `application_domain_name` to the delegated
hostname and leave `alb_certificate_arn = null`. Terraform creates a public zone,
ACM certificate and validation CNAME, waits for issuance, then attaches the
certificate to the HTTPS listener. An alias record routes the hostname to the
ALB. The original existing-certificate path remains available with managed DNS
disabled and `alb_certificate_arn` supplied.

For a fresh hostname, first plan/apply only `aws_route53_zone.application`, then
delegate the hostname to `terraform -chdir=infrastructure output -json application_name_servers` at
its provider. This one-time DNS bootstrap avoids waiting for certificate
validation before nameservers are known. After delegation, use a full-root
plan/apply with application launch enabled. Keep the validation CNAME so ACM
can renew the certificate automatically.

The current AgentDomains name is a no-card trial ending **1 January 2027 at
20:48 PKT**. Confirm the email sent to the project's budget contact. Keeping the
name beyond the trial requires a provider subscription or migration to another
hostname; no paid DNS subscription was started. The management key and provider
records are private at `/home/hassan/.local/share/devops-project-dns/`, outside
Git and Terraform. Never put that API key in GitHub variables or screenshots.
See [provider account terms](https://docs.agentdomains.co/accounts).

## Current account status

Active project: **Happy Path**, AWS account **723695983829**, Sydney
(`ap-southeast-2`), using CLI profile **devops-project-new**. The supplied AWS
Settings screen showed USD 100 of credits on the Free plan. CLI identity was
verified as `AccountFullAccessRole`; this project uses AWS's newer sign-in flow.

On 1 December 2026, Terraform created a fresh secure state bucket (five
resources) and the publishing bootstrap (16 resources). The new states contain
only resources from this account. No old-account state was migrated. ECR/IAM
and the budget were provisioned first. On 2 December, C completed the remaining
networking, DNS/certificate, ALB, private instances and scaling policy. See the
verified deployment and handoff values above/below.

## Previous account cleanup

On 30 November 2026, the user requested removal of the project from the old
AWS account `494398084821` before connecting a new account. Terraform destroyed
all 16 project resources, including ECR, IAM/OIDC, DynamoDB, networking and the
budget, followed by all five state-bucket resources. The bucket's 26 saved
object versions/delete markers were removed after both states were backed up
privately and the bootstrap state was migrated to a local backend.

No project infrastructure or budget remains in the old account. Its identifiers
are retained only in private teardown records. Use the new Sydney handoff values
below when configuring CI.

Read-only checks confirmed deletion of ECR repositories, DynamoDB tables,
budgets, S3 buckets, project roles/profile, GitHub OIDC and the project VPC.
A further 119 checks across all 17 enabled regions found no EC2 instances,
EBS volumes, public IP allocations, NAT gateways, application/network/classic
load balancers or RDS database instances. This is the scope of the cross-region
check, not an inventory of every AWS service.

Private teardown records and state backups are outside the repository at
`/home/hassan/.local/share/devops-project-cleanup-494398084821-20261130/`.
The secure DynamoDB deletion-protection default has been restored in source.

The new account ID, region, Availability Zones and state backend are now
configured. The old state archives are retained only for teardown records.

## Spending configuration

The active USD 100 monthly budget alerts at USD 50, 80, 90 and 100 of actual
charges before credits/refunds. This tracks credit consumption instead of
waiting until credits run out. Alerts do not enforce a hard spending cap, and
the overall USD 100 credit allowance does not reset every month. Check the
remaining balance in AWS Settings → Billing → Credits before the live deployment.

Current Sydney rates checked through the AWS Price List API on 1 December 2026:
NAT gateway USD 0.059/hour each, Linux `t3.micro` USD 0.0132/hour each, ALB base
USD 0.0252/hour, gp3 storage USD 0.096/GiB-month, plus public IPv4 charges.
The planned two-instance/two-NAT configuration has a baseline near USD 4.63/day,
including four public IPv4 addresses and two 12-GiB disks. Traffic processing,
CloudWatch, ECR/S3 storage, scaling/refresh instances and taxes are additional.
Those hourly network/compute resources have not started consuming credits yet.
Sources: [VPC pricing](https://aws.amazon.com/vpc/pricing/),
[EC2 pricing](https://aws.amazon.com/ec2/pricing/on-demand/),
[ALB pricing](https://aws.amazon.com/elasticloadbalancing/pricing/) and
[EBS pricing](https://aws.amazon.com/ebs/pricing/).

## Prerequisites and variables

- Terraform 1.17.x and AWS CLI v2.
- `curl` and `jq` for the local smoke-test script.
- An authenticated IAM profile with the required infrastructure permissions.
- AWS account `723695983829`, project Happy Path, region `ap-southeast-2`.
- Never put AWS credentials in Terraform files or variable files.

From the repository root:

```bash
aws login --profile devops-project-new
export AWS_PROFILE=devops-project-new
aws sts get-caller-identity
# On a fresh checkout, create the local variable file once:
cp infrastructure/terraform.tfvars.example infrastructure/terraform.tfvars
```

Edit the ignored `terraform.tfvars` and set `aws_account_id` to your actual
account ID. This account guard prevents the provider from managing resources
in a different account. `aws_region` selects the application region and
`project_name` supplies the project tag. Keep `.terraform.lock.hcl` in Git: it
records the selected AWS provider version and verified package checksums.

## State storage

Terraform state records the resources Terraform manages. Use a private S3
bucket in `ap-southeast-2` with AES256 server-side encryption, versioning, all public
access blocked and a policy requiring HTTPS. S3 lock files prevent concurrent
state changes; no separate DynamoDB locking table is needed. Restrict state
access to infrastructure operators. Application and delivery roles must not
receive state-bucket access.

The infrastructure state key is `url-shortener/terraform.tfstate`.
Here, "backend" means Terraform's state storage, not the Node.js backend
application owned by Member A.
The bucket name is supplied during initialization because a backend cannot
use ordinary Terraform input variables. Authentication comes from your local
AWS profile, not backend configuration.

The bucket must exist before the infrastructure state backend can be initialized.
Do not run an apply until the plan, costs and resource changes are approved.

### One-time backend bootstrap

This small bootstrap is separate from application provisioning because a
backend cannot create its own bucket. Keep the one-time configuration outside
the repository; all application infrastructure remains in this folder.

Bucket: `devops-project-tfstate-723695983829-ap-southeast-2`.
The approved bootstrap has been applied and its five resources verified.
Its state is stored at `bootstrap/terraform.tfstate` in this bucket with
encryption, versioning and S3 locking. A post-migration plan reported no
changes. This repository's infrastructure state backend is also initialized
at `url-shortener/terraform.tfstate`, with encryption and locking enabled.
The new-account bootstrap and publishing plans were reviewed before applying.
Member A's Node.js backend is separate from Terraform state storage.

For a rebuild, creating the bucket requires explicit approval. It incurs S3
storage and request charges, including storage for old state versions; do not assume free-tier
coverage. At the checked `ap-southeast-2` rates, 1 GB of state and old versions,
1,000 PUT/LIST requests and 1,000 GET requests cost about $0.03/month before
tax and any data-transfer charges. Actual charges depend on usage. This is
only the state-storage estimate, not the later application infrastructure.
Sources: [S3 pricing](https://aws.amazon.com/s3/pricing/) and the
[regional AWS price list](https://pricing.us-east-1.amazonaws.com/offers/v1.0/aws/AmazonS3/current/ap-southeast-2/index.json).

Create a private local working directory, then save the following Terraform
block as `main.tf` inside it:

```bash
umask 077
mkdir -p "$HOME/.local/share/devops-project-state-bootstrap-723695983829"
cd "$HOME/.local/share/devops-project-state-bootstrap-723695983829"
```

```hcl
terraform {
  required_version = "~> 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region              = "ap-southeast-2"
  allowed_account_ids = ["723695983829"]

  default_tags {
    tags = {
      Project   = "url-shortener"
      ManagedBy = "Terraform"
    }
  }
}

resource "aws_s3_bucket" "terraform_state" {
  bucket = "devops-project-tfstate-723695983829-ap-southeast-2"

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "terraform_state" {
  bucket                  = aws_s3_bucket.terraform_state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_policy" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "RequireHTTPS"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource = [
        aws_s3_bucket.terraform_state.arn,
        "${aws_s3_bucket.terraform_state.arn}/*"
      ]
      Condition = {
        Bool = { "aws:SecureTransport" = "false" }
      }
    }]
  })
}
```

Authenticate with the profile above, then run in the bootstrap directory:

```bash
terraform init
terraform fmt -check
terraform validate
terraform plan -out=bootstrap.tfplan
```

Review the five planned resources: one bucket and four security/versioning
configurations. Only after explicit approval, apply the reviewed plan with
`terraform apply bootstrap.tfplan`. If the bucket name is already taken, stop
and select another name rather than changing an existing bucket.

After all five resources are created successfully, add this block to the
bootstrap `main.tf`:

```hcl
terraform {
  backend "s3" {
    bucket       = "devops-project-tfstate-723695983829-ap-southeast-2"
    key          = "bootstrap/terraform.tfstate"
    region       = "ap-southeast-2"
    encrypt      = true
    use_lockfile = true
  }
}
```

Then run `terraform init -migrate-state` in the bootstrap directory and confirm
copying the local state into S3. Verify `terraform state list` shows all five
resources after migration. Retain the bootstrap source, lock file and private
local backups until migration is verified. Never commit those state/plan
files. The bootstrap state and infrastructure state use different keys.

## Local checks and backend initialization

Before the bucket exists, run from the repository root:

```bash
terraform -chdir=infrastructure fmt -check
terraform -chdir=infrastructure init -backend=false
terraform -chdir=infrastructure validate
```

`init -backend=false` installs the provider without accessing the S3 backend;
it does not finish backend setup. Validation checks configuration correctness
without provisioning resources. A normal plan must wait for backend setup.

After the secure bucket exists and its S3 request costs are authorized,
initialize the infrastructure state backend:

```bash
export AWS_PROFILE=devops-project-new
terraform -chdir=infrastructure init \
  -backend-config="bucket=devops-project-tfstate-723695983829-ap-southeast-2"
terraform -chdir=infrastructure fmt -check
terraform -chdir=infrastructure validate
terraform -chdir=infrastructure plan
```

`plan` previews changes. `apply` carries out an approved plan and updates state;
always review the plan first. The publishing bootstrap is approved; a full-root
apply would additionally create paid NAT infrastructure. Do not apply that
remaining plan as part of the initial image-publishing bootstrap.

## C4 foundation design

The VPC uses `10.20.0.0/16`, with DNS enabled and these non-overlapping ranges:

| Zone | Public subnet | Private subnet |
|---|---|---|
| `ap-southeast-2a` | `10.20.1.0/24` | `10.20.11.0/24` |
| `ap-southeast-2b` | `10.20.2.0/24` | `10.20.12.0/24` |

`vpc_cidr`, `public_subnet_cidrs`, `private_subnet_cidrs` and
`availability_zones` are configurable. Keep subnets within the VPC without
overlap. Both zones were confirmed available in this account.

Public subnets route through an internet gateway. Each private subnet routes
outbound internet traffic through a NAT gateway in its own zone. This preserves
outbound access if the other zone fails; NAT does not allow unsolicited inbound
connections. Automatic public IP assignment is off on all subnets. The future
public ALB and NAT gateways use their own public addresses; application
instances will run only in private subnets. S3 and DynamoDB gateway endpoints
on both private route tables avoid NAT processing for those services. They do
not provide internet access for package downloads, GitHub, SSM or ECR APIs.

Security groups allow public TCP 443 to the ALB and TCP 80 for HTTPS redirects,
then only ALB-to-instance
TCP 8080 and 3000 for frontend/backend traffic and health checks. Instances
can make outbound HTTPS connections on TCP 443. No inbound SSH is allowed.
Instances use the VPC-provided DNS resolver. The ALB and instances themselves
are added in C6; C4 creates only their security groups.

ECR repository names are `url-shortener-frontend` and `url-shortener-backend`.
Both use immutable tags, AES256 encryption and basic scan-on-push. No lifecycle
policy deletes release images, so tagged rollback images remain available.
ECR scanning does not replace Member D's required Trivy checks.

The DynamoDB table is `url-mappings`, configurable through `table_name`, with
on-demand billing and string partition key `shortCode`. `originalUrl` is stored
per item by the application, not declared as a table key. AWS-owned encryption
is the default. Deletion protection is enabled. The DynamoDB endpoint permits
only `GetItem` and `PutItem` on this table, with `aws:PrincipalArn` restricted
to the application EC2 role. Gateway endpoints require `Principal = "*"`; the
condition restricts which identity can use it. An endpoint policy does not
itself grant IAM permissions.

Budget settings are in ignored `terraform.tfvars`; the actual email is not
committed. `monthly_budget_usd` defaults to USD 100, with account-wide actual
spending notifications at 50%, 80%, 90% and 100%. Credits and refunds are excluded
so usage covered by credits still counts toward alerts. `budget_email` is sensitive
to redact it in plans, but remains in the encrypted Terraform state after an
apply. A budget alert is delayed notification, not a hard spending cap.

Two Sydney NAT gateways and their two public IPv4 addresses are approximately USD 93.44
per 730-hour month, plus NAT data processing and applicable transfer charges.
VPCs, subnets, route tables, security groups and gateway endpoints have no
hourly resource fee; ECR storage and DynamoDB on-demand usage are metered.
An alert-only AWS Budget has no additional charge. EC2, ALB and monitoring
costs would be additional in later phases. Sources:
[VPC pricing](https://aws.amazon.com/vpc/pricing/),
[ECR pricing](https://aws.amazon.com/ecr/pricing/),
[DynamoDB pricing](https://aws.amazon.com/dynamodb/pricing/on-demand/) and
[Budgets pricing](https://aws.amazon.com/aws-cost-management/aws-budgets/pricing/).

Outputs provide ECR URLs, table name/ARN, VPC/subnet and security group IDs
after provisioning. B and D will need the ECR URLs and region; B also needs
the later IAM/compute outputs. E's monitoring resources remain their own work.

## C5 IAM and GitHub OIDC

An IAM role is an identity assumed by a service or workflow. A policy lists
its allowed actions and resources. An EC2 instance profile attaches an IAM
role to instances. GitHub OIDC exchanges a signed workflow identity for
temporary AWS credentials, so workflows do not store AWS access keys.

`iam.tf` defines the GitHub provider and three separate roles:

| Planned role | Allowed work |
|---|---|
| `url-shortener-ci` | Authenticate to ECR, publish and verify images in the two project repositories |
| `url-shortener-deploy` | Verify release images, create tagged project launch-template versions, update/refresh the named project ASG and store release metadata |
| `url-shortener-ec2` | Pull project images, get/put URL mappings, connect the SSM agent and publish the agreed logs/metrics |

The Terraform trust policies require audience `sts.amazonaws.com` and the exact subject
`repo:laibulous@115396492/devops-project@1476892593:ref:refs/heads/main`.
GitHub reports `use_immutable_subject = true` for this repository. The older
name-only subject does not match its tokens. Other repositories, pull
request subjects and tag refs do not match. This covers manual rollback when
the rollback workflow is run from `main`; image tags remain independent of
the workflow branch. Do not add a GitHub Environment to these jobs without
reviewing its different OIDC subject and updating the trust policy.

The repository is configurable through `github_repository`, `github_owner_id`
and `github_repository_id`. Read the names and IDs with
`gh api repos/laibulous/devops-project --jq '{name: .full_name, owner_id: .owner.id, repository_id: .id}'`.
Verify the emitted format with
`gh api repos/laibulous/devops-project/actions/oidc/customization/sub`.
Update the owner ID on transfer; keep the numeric repository ID. See
[GitHub's immutable subject documentation](https://docs.github.com/en/actions/reference/security/oidc#immutable-subject-claims).
No GitHub OIDC
provider was found during the read-only account check. The default creates
one with GitHub's issuer and the STS audience. If a compatible provider already
exists before provisioning, set `existing_github_oidc_provider_arn` instead;
verify its issuer and audience before reuse. AWS validates GitHub's TLS chain
using its trusted CA library, so no pinned thumbprint or extra TLS provider is
needed. References: [GitHub OIDC](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws)
and [provider configuration](https://registry.terraform.io/providers/hashicorp/aws/6.74.0/docs/resources/iam_openid_connect_provider).

CI cannot deploy instances. Deployment cannot push/delete images or create
IAM roles. Instance DynamoDB access is limited to `GetItem` and `PutItem` on
the one table. None of these policies grants access to Terraform state.
Wildcard resources are limited to APIs that need them (ECR authorization,
SSM agent channels, metric publishing and selected read-only describe calls),
or identifiers not yet available, bounded by account, region and project.
Custom metrics are restricted to `cloudwatch_namespace`, default `CWAgent`.

Deployment is restricted to `${project_name}-asg`, tagged project launch
templates, the two private subnets and the application security group. It can
pass only the project EC2 role to EC2. ASG updates must specify a numeric
launch-template version, preserving explicit rollback targets. Launches require
the Project request tag, IMDSv2 and `t3.micro` or `t3.small`. Tags may be created
only during instance launch. `deployment_ami_id` defaults to null, so no image
launch permission is granted yet. In C6, select the actual AMI and set this
input to match the launch template; never replace it with an image wildcard.
Member B must preserve these settings when creating release-specific versions.
Permissions are scoped from the [AWS launch-template guidance](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-launch-template-permissions.html).

Deployment can read/write String parameters under
`/url-shortener/deployment/` for release identifiers and rollback metadata.
No parameters are created now; B owns storing the real release information.
These are not application secrets. The application currently needs no secret
beyond role-based AWS authentication, so no placeholder secret or permanent
AWS key is added. Any future secret needs its own scoped read permission.

The EC2 policy uses AWS's [minimal Session Manager agent permissions](https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-create-iam-instance-profile.html).
It does not grant arbitrary Parameter Store reads or remote-command execution
to deployment jobs. Human Session Manager access is separate from agent access.
Registration is restricted to project-tagged EC2 instance ARNs in this account
and region. `OpenDataChannel` is restricted to this account's regional session
ARNs. The other three channel actions require `Resource = "*"` and are constrained
to `aws_region`. See [SSM action scopes](https://docs.aws.amazon.com/service-authorization/latest/reference/list_ssm.html)
and [channel action scopes](https://docs.aws.amazon.com/service-authorization/latest/reference/list_ssmmessages.html).
Use a current SSM agent in C6 and verify connectivity on actual private instances.

### Coordination and later verification

- B/D: use the eventual `ci_role_arn`, `deployment_role_arn` and region outputs
  in the corresponding publishing/deployment jobs. Those jobs need
  `id-token: write` and `contents: read`; run them from `main` after required
  checks. The PR check jobs do not need an AWS role. D configures repository
  variables after roles exist; do not add permanent AWS-key secrets.
- B: agree on the ASG name `url-shortener-asg`, the Project tag, numeric launch
  template versions, and `deployment_parameter_prefix`. C6 supplies the launch
  template/ASG IDs and selected AMI; the deployment and rollback scripts remain
  B's responsibility. Terraform must not revert deployment-owned versions.
- E: proposed log groups are `/url-shortener/frontend` and
  `/url-shortener/backend`, with metrics in `CWAgent`. E must create the groups
  before AWS log forwarding starts and configure retention, dashboard, alarms
  and SNS. EC2 can create streams and write events, not create groups or change
  retention. Agree on different names/namespace before changing permissions.

Local file preparation can continue without other members' finished scripts.
After publishing bootstrap provisioning, share
the real Terraform outputs, inspect IAM role trust/permissions, have B/D test
main-branch OIDC, and verify rejected non-main identity subjects and runtime
ECR/DynamoDB/SSM access. Local validation is not a live authorization test.

At the C5 preparation checkpoint, formatting and validation passed. Its temporary local-state plan reported
`42 to add, 0 to change, 0 to destroy`, including eight new IAM resources on
top of the 34 C4 resources. Local checks confirmed the exact GitHub trust
conditions, EC2-only service trust, scoped resource references and disabled
AMI grant. No AWS permission changes, S3 backend requests or GitHub setting
changes were made. The temporary preview and private variable copy were removed.

## Publishing bootstrap status

The approved Terraform apply created **16 resources**, with zero changes or
deletions: two immutable ECR repositories, GitHub OIDC, three roles and their
inline policies, the EC2 instance profile, the budget, and the VPC, two private
subnets, application security group and DynamoDB table required by those IAM
policies. Live read-only checks verified repository encryption/scanning,
main-only GitHub trust, attached role policies and all four budget thresholds.
These new-account resources are recorded in the encrypted, locked Sydney S3 state.

Give B/D these new-account values; they are identifiers, not credentials:

```text
AWS_REGION=ap-southeast-2
FRONTEND_ECR_URL=723695983829.dkr.ecr.ap-southeast-2.amazonaws.com/url-shortener-frontend
BACKEND_ECR_URL=723695983829.dkr.ecr.ap-southeast-2.amazonaws.com/url-shortener-backend
CI_ROLE_ARN=arn:aws:iam::723695983829:role/url-shortener-ci
DEPLOYMENT_ROLE_ARN=arn:aws:iam::723695983829:role/url-shortener-deploy
```

These are handoff labels. B's implemented workflows read GitHub repository
variables named `AWS_REGION`, **`AWS_CI_ROLE_ARN`**, **`AWS_DEPLOY_ROLE_ARN`**,
`ASG_NAME` and `APP_URL`. Map `CI_ROLE_ARN` and `DEPLOYMENT_ROLE_ARN` above to
those exact `AWS_*` names. The frontend/backend repository names are already
used by B's scripts and workflow. C supplies `ASG_NAME` and `APP_URL` after
application provisioning; B/D configure the repository variables.

After applying the configuration, print the complete non-secret handoff with:

```bash
terraform -chdir=infrastructure output -json github_actions_variables
```

This output is added to state by the next apply; it is not available from the
older bootstrap state. The ASG and application URL values remain null while
`enable_application = false`. Never configure them as the literal string `null`.
The first main-branch run can publish images before the ASG exists, but its
deployment job cannot succeed until C has provisioned the application and B/D
have set both variables. Once provisioned, rerun the failed deployment job.

The updated Terraform trust accepts only `laibulous/devops-project` workflows running from
`main`, with audience `sts.amazonaws.com`. Jobs need `id-token: write` and
`contents: read`; these values are not AWS key secrets. ASG/ALB identifiers
will only exist after a funded live deployment. The deployment policy still
has no AMI launch grant because `deployment_ami_id` is null.

This was a one-time **targeted bootstrap** to unblock initial image publishing
without starting NAT gateways or instances. The reviewed plan targeted these
resource addresses and their dependencies:

```text
aws_iam_role_policy.ci
aws_iam_role_policy.deployment
aws_iam_role_policy.ec2
aws_iam_instance_profile.application
aws_budgets_budget.monthly
```

Targeting is not the routine deployment workflow. Future infrastructure work
uses a reviewed full-root plan; application delivery uses B's scripts. The
remaining configuration includes hourly-billed networking; provision it with
the initial application after the scanned images are available. B/D can continue
preparing and testing their code locally.
Image storage and S3 state remain metered; the existing resources do not
establish a guaranteed zero-cost account.

A historical post-bootstrap full-root plan verified the 16 existing resources were
unchanged and reported `26 to add, 0 to change, 0 to destroy`. Those remaining
resources were left unapplied until the first application deployment, now complete.

## PR security fixes

The SonarCloud findings on PR #2 were traced to `terraform:S6304`, `S6270`,
`S6258` and `S5332`. The code now scopes SSM registration and sessions,
restricts the DynamoDB endpoint identity, enables private ALB/S3 access logs,
and serves the application through HTTPS with an HTTP redirect.

GitHub reports the repository is now `laibulous/devops-project`, so the default
OIDC subject was updated to the current owner. On 2 December, the two trust
updates and the EC2/endpoint/logging/HTTPS security changes were applied and
verified in AWS. No scanner exclusions, quality-gate
settings or D-owned workflow files were changed. Hosted checks must run again
on the pushed branch before the PR can be called green.

At the earlier preparation checkpoint, local verification passed: Terraform formatting/validation, five isolated mocked
Terraform cases covering the security changes and invalid HTTPS inputs, bootstrap
Bash syntax, ESLint, Prettier and all 16 Jest tests. The live applies were completed
later as recorded in the verified deployment section.

## C6 compute and load balancing

`enable_application` defaults to `false`: no ALB, target groups, launch
template, ASG or scaling policy is created at the initial image-publishing
checkpoint. This does not make the C4 foundation free or authorize an apply.
When enabled, C6 adds 25 resources including HTTPS and access-log storage; minimum and initial desired ASG
capacity are both two, with a maximum of four across both private subnets.
Keep the input enabled after provisioning; disabling it would plan deletion
of those application and logging resources, including saved log objects.

The public HTTPS ALB sends `/api/*` and `/r/*` to backend port 3000 and all
other requests to frontend port 8080. Target groups check `/api/health` and
`/health` respectively, requiring HTTP 200. Initial ASG creation waits up to
20 minutes for two healthy instances in both groups. ELB health checks replace
unhealthy instances after a 600-second bootstrap grace period. CPU target
tracking aims for 60%, with a 300-second warmup. Its automatically managed
scaling alarms are separate from E's two application alarms.

HTTP port 80 only redirects to HTTPS port 443. Before enabling the application,
set `manage_application_dns = true` for a delegated hostname, or supply
`alb_certificate_arn` from this account and region. Set `application_domain_name`
to the matching hostname. Managed DNS creates its Route 53 alias automatically;
otherwise point the hostname to `alb_dns_name` using a DNS CNAME or alias record.
`alb_url` uses the matching HTTPS hostname, and bootstrap sets `PUBLIC_BASE_URL`
to the same URL. The AWS-generated ALB DNS name is a DNS target, not the
certificate's hostname; using it directly causes TLS validation to fail.
The current hostname and certificate are managed by the DNS configuration above.

ALB access logs go to a private SSE-S3-encrypted, versioned S3 bucket. Its S3
server-access logs go to a second private bucket to avoid recursive logging.
Policies allow only the appropriate AWS log-delivery service and constrain
its source. Public access and ACLs are blocked; bucket policies require HTTPS.
Logs expire after 30 days, old versions after seven days. S3 storage and requests
are metered when deployed; see [S3 pricing](https://aws.amazon.com/s3/pricing/).
These two log buckets use `force_destroy = true` so a reviewed teardown removes
their log objects too. Export grading evidence before destroying them. The
Terraform state bucket remains separate and protected. See [ALB access logs](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-access-logging.html).

The launch template uses a pinned Amazon-owned, available Amazon Linux 2023
x86_64 AMI. `deployment_ami_id` must match the AMI checked by the data source
and the image permission in `iam.tf`. The default instance is `t3.micro`;
`t3.small` is also allowed if memory measurements require it. Standard CPU
credits avoid surplus-credit charges. Instances have encrypted 12-GiB gp3
root disks, no public IP, no SSH key and only the application security group.
IMDSv2 is mandatory with hop limit two so the backend container can obtain
temporary instance-role credentials. SSM Agent provides administrative access.

`user-data.sh.tftpl` installs Docker, AWS CLI and SSM Agent, then downloads
Compose v5.6.0 with a pinned SHA-256 checksum. It embeds the existing
`../docker-compose.prod.yml` unchanged, authenticates to ECR using the EC2
role, pulls both images with the same release tag, removes the Docker login
token and starts the stack through a systemd unit. The unit restarts the
already-pulled stack on reboot. Local health checks fail bootstrap if either
service never becomes ready. Diagnostics are in
`/var/log/cloud-init-output.log`, `journalctl -u url-shortener` and
`docker compose --project-name url-shortener -f /opt/url-shortener/docker-compose.prod.yml logs`.
No AWS access keys or application secrets are embedded.

References: [Docker's plugin installation instructions](https://docs.docker.com/compose/install/linux/),
[Compose v5.6.0 release](https://github.com/docker/compose/releases/tag/v5.6.0),
[AL2023 packages](https://docs.aws.amazon.com/linux/al2023/ug/image-comparison.html)
and [ASG capacity and refresh settings](https://registry.terraform.io/providers/hashicorp/aws/6.74.0/docs/resources/autoscaling_group).

### C7 integration checkpoint with B and D

The initial image publication and application provisioning are complete for this
account. For a rebuild, use this order so EC2 never starts before images exist:

1. C provisions only the ECR/IAM publishing bootstrap described above, with `enable_application = false`.
   This step is complete for this account, including the corrected immutable
   OIDC trust and the three publishing/role GitHub variables; the ECR URLs, region and
   role ARNs are listed above for B/D.
2. B/D publish the exact CI-scanned **linux/amd64** frontend and backend images
   under the same immutable commit SHA or semantic version tag. Confirm both
   exist in ECR and the required checks passed; do not use `latest` or bypass
   scanning for an initial deployment. This step completed on 2 December for
   release `1.0.39` / SHA `991002be96531c0f02119538e71a2b04f98fa42a`.
3. C selects and pins an AL2023 AMI in the chosen region. The public SSM
   parameter `/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64`
   supplies a candidate ID. Set `deployment_ami_id`, `initial_release_tag`,
   `application_domain_name`, `manage_application_dns = true` and
   `enable_application = true` in the ignored `terraform.tfvars` (or use an
   existing `alb_certificate_arn` with managed DNS disabled). Delegate DNS before
   certificate validation and the HTTPS smoke test.
4. Review the remaining credit, expected cost and deployment duration, then a
   full-root plan before an approved apply. This creates the remaining network
   infrastructure and application. Both ECR image data sources
   must succeed before the launch template and ASG can be created; a missing
   tag cannot launch application instances. These checks establish existence,
   while CI evidence establishes that the images were scanned.
5. Verify both target groups have two healthy instances across the two AZs,
   SSM connectivity, both health endpoints, shortening and redirects through
   `alb_url`. Share `launch_template_id`, `autoscaling_group_name` and both
   target group ARNs with B; E also gets `alb_arn_suffix` for metrics.

After apply and DNS setup, run these read-only checks with the project profile:

```bash
export AWS_PROFILE=devops-project-new
export AWS_DEFAULT_REGION=ap-southeast-2
aws iam get-role --role-name url-shortener-ci --query 'Role.AssumeRolePolicyDocument'
aws iam get-role --role-name url-shortener-deploy --query 'Role.AssumeRolePolicyDocument'
aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names url-shortener-asg
aws ec2 describe-instances --filters Name=tag:Project,Values=url-shortener Name=instance-state-name,Values=running --query 'Reservations[].Instances[].{ID:InstanceId,AZ:Placement.AvailabilityZone,Subnet:SubnetId,PublicIP:PublicIpAddress,Metadata:MetadataOptions}'
aws ssm describe-instance-information --query 'InstanceInformationList[].{ID:InstanceId,Status:PingStatus}'
aws elbv2 describe-target-health --target-group-arn "$(terraform -chdir=infrastructure output -raw frontend_target_group_arn)"
aws elbv2 describe-target-health --target-group-arn "$(terraform -chdir=infrastructure output -raw backend_target_group_arn)"
scripts/smoke-test.sh "$(terraform -chdir=infrastructure output -raw alb_url)"
```

Confirm two healthy targets in each group, instances in separate AZs without
public IPs, and both instances online in SSM. Save sanitized screenshots in
`docs/evidence/C-infrastructure/` for the topology, OIDC trust, private instances,
ALB/ASG, target health and working HTTPS application. These checks and screenshots
were captured on 2 December. The raw AWS responses, live smoke output and browser
screenshot are saved there; the verification image is labeled as a rendering of
recorded CLI results, not an AWS Console screenshot. Both instances independently
returned the same DynamoDB mapping in the SSM probes in `shared-data.json`.

### Terraform and deployment ownership

C owns networking, IAM, the launch-template infrastructure settings, target
groups, ASG minimum/maximum and scaling policy. B owns release-specific launch
template versions, their descriptions and the ASG's active **numeric** version.
Target tracking owns desired capacity. Terraform ignores launch-template
`user_data` and `description`, ASG
`launch_template[0].version` and `desired_capacity` after creation, so a later
apply does not reset a release or scale-out event.

B's `deploy.sh` must copy the ASG's currently active numeric template version,
decode its user data, replace the single `RELEASE_TAG='...'` assignment, and
create a new version while preserving all other settings and the template
description. Both image URLs derive from that assignment. Verify both tags
first, save the old working tag/version, select the new numeric version, and
start/wait for a rolling refresh and both target groups. Use 100% minimum
healthy capacity, 150% maximum healthy capacity and a 300-second warmup so a
replacement can start before an old instance stops. The maximum ASG capacity
is four. B handles failed health/smoke tests and rollback using the saved
working version, including during manual rollback. Do not use `$Latest`,
`$Default`, SSH, or change the template's default version.

Changing `initial_release_tag` is not an application deployment. Bootstrap or
Compose changes also need coordination: ignored user data will not be updated
by an ordinary Terraform apply. C supplies the revised bootstrap to B for a
new version based on the active release. Infrastructure changes such as an
AMI update can create a template version, but do not automatically select it
in the ASG; C and B must merge the current release and roll that version out.
Never assume the highest template version is the working release: it may
belong to a failed deployment. B's scripts and workflows are under
`scripts/` and `.github/workflows/`; the first live deployment and rolling refresh
passed. `deployment-verification.json` records the final release and workflow result.

E's agent configuration, log forwarding, dashboard and alarms remain the C8
integration checkpoint. C6 does not install a placeholder monitoring config
or claim centralized logs/memory metrics are working.

At the historical C6 preparation checkpoint, checks passed for formatting, provider validation, production Compose config,
rendered bootstrap Bash syntax, exact Compose embedding and the 16-KiB user-data
limit. The default local-state plan reported `42 to add, 0 to change, 0 to destroy`
with application launch disabled. Six isolated mocked Terraform checks passed
for the disabled gate, missing inputs, forbidden/unsafe tags, enabled instance
and health settings, and preservation of release user data. Mocked actions
created no AWS resources. Live package installation, ECR pulls, SSM, rolling
refresh and ALB health were subsequently verified during the completed C7 deployment.

On 2 December 2026, local formatting and provider validation passed again after
adding the workflow handoff output. Ten isolated mocked Terraform cases passed
for the publishing gate, missing launch inputs, mutable/unsafe release tags,
enabled HTTPS/private-instance/health settings, preservation of release user
data, exact immutable OIDC subject, rejection of a wildcard owner ID, managed DNS
input validation, managed-certificate launch and safe service log delivery.
The rendered bootstrap passed Bash syntax, matched production Compose
exactly and measured 3,853 bytes against EC2's 16-KiB limit. After renewing the
expired session, the live plans and account checks above succeeded, and the
approved OIDC repair and full application provisioning were applied. A final
full-root plan reported no changes. Temporary test fixtures were kept outside
the repository and used a local backend with a mocked AWS provider.

## Cleanup

The old-account cleanup is complete as recorded above. Keep the current live
deployment running until grading finishes. Application teardown will
use an explicitly approved `terraform destroy` from this folder. Keep the
state bucket while destroying application resources. The bootstrap bucket is
protected by `prevent_destroy`; deleting it, all state versions and bootstrap
resources requires a separate reviewed cleanup after grading. Never delete
state to bypass an error.
