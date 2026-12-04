# DevOps Engineer Assessment - Care Guide

A small web service using Python FastAPI.

## Step 1: Application & Containerization

### Prerequisites

- Python 3.12 or later
- [uv](https://docs.astral.sh/uv/)
- Docker Engine or Docker Desktop with Docker Compose

### Application

The FastAPI service provides:

| Endpoint | Purpose |
| --- | --- |
| `GET /` | Returns the service message, status, and version |
| `GET /health` | Liveness/readiness health check |
| `GET /metrics` | Prometheus metrics, including request counts, errors, and latency |

The application reads `APP_PORT`, `APP_LOG_LEVEL`, and `APP_ENVIRONMENT` from environment variables. Defaults are port `8000`, log level `INFO`, and environment `development`. The example values are in `app/.env.example`; do not commit a real `.env` file.

Application lifecycle and request logs are emitted as JSON to stdout. Uvicorn also emits its own server logs.

### Run tests

From the repository root:

```bash
cd app
uv sync
uv run pytest
```

### Build and run with Docker Compose

From the repository root:

```bash
docker compose up --build -d
docker compose ps
```

The service is available at:

- <http://localhost:8080/> — service response
- <http://localhost:8080/health> — health check
- <http://localhost:8080/metrics> — Prometheus metrics

To view application logs:

```bash
docker compose logs app
```

To stop the service:

```bash
docker compose down
```

Compose configures a health check, restart policy, and CPU and memory limits for the service.

### Container image

The image is built from a pinned Python Alpine base image using a multi-stage Dockerfile. The runtime image runs the application as a non-root user and includes an image health check and OCI metadata labels.

Image: `devops-assessment-service:0.1.0`

Docker Desktop reported **118 MB disk usage** and **28.5 MB content size** for this local image.

## Step 2: CI/CD Pipeline

The GitHub Actions workflow at `.github/workflows/ci.yml` runs for pull requests targeting `main` and pushes to `main`.

The current checks:

- Install the locked Python dependencies with `uv`.
- Run Ruff lint and formatting checks.
- Run pytest with coverage reporting and an 80% minimum coverage threshold.
- Lint the Dockerfile with Hadolint.
- Run ShellCheck on shell scripts when present.
- Build the Docker image and scan it with Trivy. The workflow fails on CRITICAL vulnerabilities.

The workflow uses read-only repository permissions, disables persisted checkout credentials, applies a job timeout, and cancels superseded runs on non-main branches.

### Current scope and remaining work

This workflow currently validates pull requests and builds/scans a local CI image. Publishing multi-architecture images to ECR and deploying them to EC2 with a health check and automatic rollback are not yet implemented. Those will be added after the registry and Terraform deployment target are ready.

No AWS secrets are currently required by this validation workflow. The future deployment workflow will use GitHub OIDC and AWS IAM role assumption rather than long-lived AWS access keys; required repository/environment variables will be documented when that workflow is added.

## Step 3: Infrastructure as Code

Terraform provisions the staging deployment target in AWS. The infrastructure uses a dedicated VPC with a public subnet, an Internet Gateway, an ECR repository, and an EC2 instance running the application container.

### Architecture and security

- **Terraform state:** Stored in a private S3 bucket with server-side encryption, versioning, TLS-only access, and S3-native state locking (`use_lockfile`). Bootstrap and environment state use separate keys.
- **Network:** The application runs in a dedicated VPC. The security group allows inbound application traffic on port `8000` only from an explicitly configured IPv4 CIDR (for example, `YOUR_PUBLIC_IP/32`). SSH (port `22`) is not open.
- **Instance access:** Use AWS Systems Manager Session Manager (SSM) to manage the EC2 instance; no SSH key or inbound SSH rule is required.
- **IAM:** The EC2 instance profile grants ECR image-pull permissions scoped to the application repository, CloudWatch Logs write access scoped to the application log group, and the managed SSM core policy.
- **Logging:** Container stdout and stderr are sent to CloudWatch Logs. The log group has a configured retention period.
- **Image:** The instance runs an immutable, commit-SHA-tagged image from ECR. The ECR repository scans images on push and has a lifecycle policy for older SHA-tagged images.
- **Metadata and storage:** The instance requires IMDSv2; its encrypted root volume uses `gp3`.

This is a small, single-instance assessment deployment, not a highly available production architecture. A production design would typically place instances in private subnets behind a load balancer, use multiple Availability Zones, and add managed scaling and deployment controls.

### Environments

The same Terraform module and root configuration support staging and production. Environment-specific `.tfvars` and backend configuration files keep settings and state separate:

- `terraform/staging.tfvars.example`
- `terraform/production.tfvars.example`
- `terraform/backend-staging.hcl`
- `terraform/backend-production.hcl`

Copy an example to its corresponding local `.tfvars` file, provide the environment-specific values, and keep the real `.tfvars` files out of Git. Do not store AWS credentials or secrets in Terraform variable files.

### Provisioning

Authenticate to AWS using the AWS CLI or your organization’s approved identity method. For a first-time staging setup:

1. Configure and apply `terraform/bootstrap/` to create the remote-state bucket.
2. Initialize the main Terraform root with the staging backend configuration.
3. Apply the network and ECR resources with `deploy_instance = false`.
4. Build and push an immutable image to ECR.
5. Set `image_uri` to that pushed image and `deploy_instance = true`.
6. Review the Terraform plan, then apply to create the EC2 instance.

Example commands (run from the repository root):

```bash
terraform -chdir=terraform/bootstrap init
terraform -chdir=terraform/bootstrap plan
terraform -chdir=terraform/bootstrap apply

terraform -chdir=terraform init -backend-config=backend-staging.hcl
terraform -chdir=terraform fmt -recursive
terraform -chdir=terraform validate
terraform -chdir=terraform plan -var-file=staging.tfvars
```

Review every plan before applying. The first bootstrap apply creates AWS resources and may incur charges. The EC2 instance must not be created until its referenced image is available in ECR.

### Verification

The staging deployment was verified by:

- Confirming the instance registered as **Online** in Systems Manager.
- Using SSM to confirm the application container was running and healthy.
- Requesting `/health` locally on the instance and receiving HTTP 200.
- Confirming application JSON logs and server access logs arrived in the configured CloudWatch log group.
- Running Terraform plan again and confirming **No changes**.

The security group restricts direct HTTP access to the configured source CIDR. When that public IP changes, update the local staging variables before testing from that network. SSM-based checks do not require opening SSH or making the service publicly accessible.

### Cleanup

 Retain the Terraform state bucket until the infrastructure state is no longer needed; it is protected against accidental deletion. Empty the ECR repository’s images before destroying the repository because repository deletion is configured to fail when images remain.