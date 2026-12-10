# DevOps Engineer Assessment - Care Guide

A small web service using Python FastAPI.

> [!IMPORTANT]
> **AWS deployment status:** The staging AWS infrastructure was intentionally destroyed after validation to avoid ongoing costs. The main-branch deployment workflow cannot complete its AWS deployment until the Terraform-managed resources are recreated. The staging deployment was previously verified successfully; pull-request CI checks are separate.

## Architecture Overview

![Architecture overview](docs/architecture.png)

## Design Decisions

- **Alpine instead of distroless:** The multi-stage Alpine image keeps the runtime relatively small while retaining a familiar base for Python dependencies and troubleshooting. Distroless can further reduce the runtime attack surface, but offers fewer diagnostic tools and needs careful validation of Python runtime dependencies.
- **EC2 for the AWS assessment deployment:** EC2 makes the host, IAM instance profile, SSM access, and container deployment steps explicit. ECS would reduce host-management work for a production container service; EKS is appropriate when Kubernetes capabilities justify its additional operational complexity. Minikube demonstrates the Kubernetes deployment separately.
- **Image tags and secrets:** CI publishes commit-SHA and unique build tags to an immutable ECR repository so a release can be identified and rolled back. GitHub Actions uses OIDC instead of stored AWS access keys. Real Terraform variable files and Kubernetes secret values are kept out of Git; a production deployment should source application secrets from AWS Secrets Manager.
- **Log labels:** Alloy adds a stable `job="docker"` label for Loki queries. Avoiding volatile or high-cardinality labels such as request IDs keeps log streams manageable; useful detail stays in the log body.

## Deployment & Rollback Strategy

A push to `main` triggers GitHub Actions to lint, test, scan, and build the application image. The deployment workflow authenticates to AWS using GitHub OIDC, publishes immutable image tags to ECR, then uses SSM to run the deployment script on the EC2 instance. The script checks the local `/health` endpoint after deployment; if the check fails, it restores the prior container image.

The EC2 staging deployment was verified, then its AWS infrastructure was intentionally destroyed to avoid ongoing costs. Recreate the Terraform-managed infrastructure before expecting the AWS deployment job to complete again.

For Kubernetes, the Deployment uses a rolling update with `maxUnavailable: 0`. If the rollout is unhealthy, use `kubectl rollout undo deployment/assessment-service -n devops-assessment` to restore the previous revision.

## Security Considerations

- **Credentials and secrets:** GitHub Actions uses OIDC rather than long-lived AWS access keys. Real Terraform variable files and secret values are not committed. Kubernetes secrets are created locally for the demo; use AWS Secrets Manager for production secrets.
- **Image security:** CI scans built images with Trivy and fails on critical findings. ECR scans pushed images; immutable commit/build tags support traceability and rollback.
- **IAM and access:** EC2 permissions are scoped to required ECR, CloudWatch Logs, and SSM operations. The instance is managed with SSM, so SSH access is not opened.
- **Host and container hardening:** The EC2 root volume is encrypted and requires IMDSv2. The app container runs as non-root; Kubernetes also uses a read-only root filesystem.
- **Monitoring exposure:** Grafana is bound to localhost; Prometheus, Loki, and Alloy are not published to host ports.

## Estimated AWS Cost

Approximate monthly cost for an always-on assessment deployment in `ap-southeast-1`, using 730 hours per month and low traffic:

| Resource | Assumption | Estimated monthly cost (USD) |
| --- | --- | ---: |
| EC2 | 1 × `t3.micro` On-Demand instance | ~$9.64 |
| EBS | 10 GB `gp3` root volume | ~$0.96 |
| Public IPv4 | 1 in-use address, 730 hours | ~$3.65 |
| ECR | Up to 5 GB of private images | ~$0.50 |
| CloudWatch Logs and S3 state | Low-volume logs and a small state bucket | ~$1–5 |
| **Estimated total** | Before tax and variable data transfer | **~$16–20/month** |

This is a low-cost, single-instance baseline, not a resilient production setup. A production design with redundancy would cost more.

## What I Would Improve With More Time

- Run the AWS application behind a load balancer.
- Add automated tests for the health script’s warning, critical, and log-rotation cases.
- Configure alert notifications and validate alert delivery.

## AI Tool Use

I used AI to speed up parts outside my day-to-day focus—like writing pytest tests and generating Grafana dashboard JSON—and to help troubleshoot issues along the way.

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
| `GET /health` | health check |
| `GET /metrics` | Prometheus metrics, including request counts, errors, and latency |

The application reads `APP_PORT`, `APP_LOG_LEVEL`, and `APP_ENVIRONMENT` from environment variables. Defaults are port `8000`, log level `INFO`, and environment `development`. The example values are in `app/.env.example`.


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


### Container image

The image is built from Python Alpine base image using a multi-stage Dockerfile. The runtime image runs the application as a non-root user and includes an image health check and OCI metadata labels.

Image: `devops-assessment-service:0.1.0`

Docker Desktop reported **118 MB disk usage** and **28.5 MB content size** for this local image.

### Step 2: CI/CD

On pushes to `main`, `.github/workflows/deploy.yml`:

- Authenticates to AWS through GitHub OIDC and the `staging` GitHub Environment.
- Builds and pushes `linux/amd64` and `linux/arm64` images to ECR with GitHub Actions layer caching.
- Tags images with the commit SHA and a unique SemVer prerelease tag, such as `0.1.0-build.42.1`.
- Uses SSM to run `scripts/deploy_ec2.sh` on the staging instance. The script checks `/health` locally and restores the previous image if the new deployment fails.

Configure these **repository environment variables** in GitHub under **Settings → Environments → staging**:

| Variable | Value |
| --- | --- |
| `AWS_ROLE_ARN` | ARN of the `care-guide-github-actions-staging` role (see below) |
| `AWS_REGION` | AWS region for the deployment |
| `ECR_REPOSITORY` | Full ECR repository URL (Terraform output `ecr_repository_url`) |
| `EC2_INSTANCE_ID` | Terraform output `instance_id` |

Restrict the `staging` environment to deployments from `main`. No GitHub secrets are required: AWS access uses short-lived OIDC credentials, and nothing else is sensitive.

The GitHub OIDC provider and deploy role are created manually in IAM, outside Terraform, so they survive `terraform destroy`:

- **OIDC provider:** `token.actions.githubusercontent.com`, audience `sts.amazonaws.com` (one per AWS account).
- **Role `care-guide-github-actions-staging`:** its trust policy only allows this repository's `staging` GitHub Environment. Its inline policy grants:
  - `ecr:GetAuthorizationToken`, plus image push actions on the `care-guide-staging` repository;
  - `ssm:SendCommand` with the `AWS-RunShellScript` document, on instances tagged `Project=care-guide` and `Environment=staging`;
  - `ssm:GetCommandInvocation`, to read the deploy result.

The deploy step uses the container name `care-guide-staging`, host port `8000` and log group `/care-guide/staging/app`. These must match Terraform's `${project}-${environment}` naming and `host_port`.

## Step 3: Infrastructure as Code

Terraform provisions the deployment target in AWS: a dedicated VPC with a public subnet and Internet Gateway, an ECR repository, a CloudWatch log group, an IAM instance profile, and an EC2 instance that runs the application container.

### Structure

```text
terraform/
├── bootstrap/            # S3 state bucket (applied once, local state)
├── modules/
│   ├── networking/       # VPC, public subnet, IGW, route table, locked default SG
│   ├── security/         # App security group
│   ├── ecr/              # Image repository and lifecycle policy
│   ├── iam/              # EC2 role and instance profile
│   ├── logging/          # CloudWatch log group with retention
│   └── ec2/              # Instance and user data
└── environments/
    ├── staging/          # Staging stack: backend, tfvars, module wiring
    └── production/       # Same modules, production values
```

### Architecture and security

- **Terraform state:** Stored in a private S3 bucket with server-side encryption, versioning, blocked public access, TLS-only access, and S3-native state locking (`use_lockfile`). Each environment has its own state key.
- **Network:** The application runs in a dedicated VPC. The security group allows inbound traffic only on the application host port (`8080`) from `allowed_ingress_cidrs`, and outbound traffic only on HTTPS (`443`). SSH (port `22`) is not open. The VPC's default security group has no rules.
- **Instance access:** Use AWS Systems Manager Session Manager (SSM) to manage the EC2 instance.
- **IAM:** The EC2 instance profile grants ECR image-pull permissions scoped to the environment's repository, CloudWatch Logs write access scoped to the environment's log group, and the managed SSM core policy. No static access keys are used.
- **Bootstrap:** User data installs Docker, logs in to ECR with the instance role, pulls the image (retrying while it is not yet available), and runs the container with `-p 8080:8000`.
- **Logging:** The Docker `awslogs` driver sends container stdout and stderr to `/<project>/<environment>/app` in CloudWatch Logs. Retention is 7 days in staging and 30 days in production.
- **Image:** The ECR repository uses immutable tags, scans images on push, and keeps only the last 10 images.
- **Host:** The root volume is encrypted, and the instance requires IMDSv2.

The GitHub Actions OIDC provider and deploy role are created manually in IAM, outside Terraform.

### Environments

Staging and production use the same modules. Only the values differ:

| Setting | Staging | Production |
| --- | --- | --- |
| `environment` | `staging` | `prod` |
| State key | `staging/terraform.tfstate` | `prod/terraform.tfstate` |
| VPC / subnet CIDR | `10.0.0.0/16` / `10.0.1.0/24` | `10.1.0.0/16` / `10.1.1.0/24` |
| Log retention | 7 days | 30 days |

Each directory has a `terraform.tfvars.example`. Copy it to `terraform.tfvars` and adjust it; real `terraform.tfvars` files are not committed.

### Provisioning

Authenticate to AWS using the AWS CLI or your organization's approved identity method. Run commands from the repository root.

1. Create the state bucket:

   ```bash
   cp terraform/bootstrap/terraform.tfvars.example terraform/bootstrap/terraform.tfvars
   # set a globally unique state_bucket_name
   terraform -chdir=terraform/bootstrap init
   terraform -chdir=terraform/bootstrap apply
   ```

2. Set that bucket name in `terraform/environments/staging/backend.tf`, then initialize and check the environment:

   ```bash
   cp terraform/environments/staging/terraform.tfvars.example terraform/environments/staging/terraform.tfvars
   terraform -chdir=terraform/environments/staging init
   terraform -chdir=terraform/environments/staging fmt -recursive
   terraform -chdir=terraform/environments/staging validate
   ```

3. Create the ECR repository first, then push the image tag set in `image_tag`:

   ```bash
   terraform -chdir=terraform/environments/staging apply -target=module.ecr
   REPO=$(terraform -chdir=terraform/environments/staging output -raw ecr_repository_url)
   aws ecr get-login-password --region ap-southeast-1 | docker login --username AWS --password-stdin "${REPO%%/*}"
   docker build --platform linux/amd64 -t "$REPO:v1" ./app
   docker push "$REPO:v1"
   ```

4. Review the plan, then apply the rest of the stack:

   ```bash
   terraform -chdir=terraform/environments/staging plan -out staging.tfplan
   terraform -chdir=terraform/environments/staging apply staging.tfplan
   ```

5. Wait about two minutes for user data to finish, then check the app:

   ```bash
   curl http://$(terraform -chdir=terraform/environments/staging output -raw public_ip):8080/health
   ```

Production follows the same steps in `terraform/environments/production`.

### Verification

Staging was applied and verified by:

- Requesting `http://<public-ip>:8080/health` from outside AWS and receiving `{"status":"healthy"}`.
- Confirming application JSON logs and access logs arrived in the `/care-guide/staging/app` log group.
- Running `terraform plan` again and confirming **No changes**.

Production was planned but not applied: `terraform plan` shows 17 resources to add, 0 to change, 0 to destroy.

### Cleanup

Destroy the environment, then the state bucket:

```bash
terraform -chdir=terraform/environments/staging destroy
terraform -chdir=terraform/bootstrap destroy
```

The ECR repository is set to `force_delete` and the state bucket to `force_destroy` so that the assessment can be torn down completely. Remove both settings for a real production setup.

 ## Step 4: Kubernetes Deployment

The application is deployed to a local Minikube cluster in the `devops-assessment` namespace. The manifests are in `k8s/`.

### Deploy locally

Prerequisites: Docker, Minikube, and `kubectl`.

```bash
minikube start --driver=docker
kubectl apply -f k8s/
kubectl rollout status deployment/assessment-service -n devops-assessment
kubectl get deployment,pods,service,hpa -n devops-assessment
```

The Deployment runs two replicas with a rolling update strategy, readiness and liveness probes, CPU/memory requests and limits, and a non-root security context with a read-only root filesystem. Configuration is supplied by a ConfigMap. A Kubernetes Secret is created locally for the demonstration; no Secret manifest or secret value is committed to the repository.

The Service is internal (`ClusterIP`). Access the app locally using the documented port-forward alternative:

```bash
kubectl port-forward -n devops-assessment service/assessment-service 8081:8000
```

In another terminal:

```bash
curl -i http://127.0.0.1:8081/health
curl -s http://127.0.0.1:8081/
```

Stop port-forwarding with `Ctrl+C`.

### Horizontal Pod Autoscaler

The HPA scales the Deployment between 2 and 5 replicas when average CPU utilization exceeds 70% of the requested CPU.

```bash
kubectl top nodes
kubectl get hpa -n devops-assessment
```

### Rolling update and rollback demonstration

For the local demonstration, build and load the next image version, update the image in `k8s/deployment.yaml`, and apply it:

```bash
docker build --build-arg APP_VERSION=0.1.1 \
  -t devops-assessment-service:0.1.1 ./app
minikube image load devops-assessment-service:0.1.1
kubectl apply -f k8s/deployment.yaml
kubectl rollout status deployment/assessment-service -n devops-assessment
```

Verify the new version through the Service using the port-forward commands above. Roll back to the prior Deployment revision:

```bash
kubectl rollout undo deployment/assessment-service -n devops-assessment
kubectl rollout status deployment/assessment-service -n devops-assessment
curl -s http://127.0.0.1:8081/
```

The demonstration rolled forward to version `0.1.1`, then `kubectl rollout undo` restored version `0.1.0`; the health endpoint returned HTTP 200 after rollback.

### Production considerations for EKS


For production, I would run the app on Amazon EKS, expose it through an ingress/load balancer, store secrets in AWS Secrets Manager, and enable node autoscaling.
## Step 5: Monitoring and Observability

The local monitoring stack uses Prometheus, Grafana, Loki, Grafana Alloy, Node Exporter, and cAdvisor. Grafana is available at `http://localhost:3000`; only Grafana is published to the host. Prometheus retains metrics for 15 days, and Loki retains logs for 7 days.

### Run the application and observability stack locally

Prerequisite: Docker Engine or Docker Desktop with Docker Compose. Run commands from the repository root.

Start the application:

```bash
docker compose up --build -d
curl -fsS http://localhost:8080/health
```

Start the monitoring stack. Enter a Grafana admin password when prompted:

```bash
read -rsp "Grafana admin password: " GRAFANA_ADMIN_PASSWORD
printf '\n'
export GRAFANA_ADMIN_PASSWORD
docker compose -f docker-compose.monitoring.yml up -d
docker compose -f docker-compose.monitoring.yml ps
```

Open <http://localhost:3000> and sign in as `admin` with the password you entered. The Prometheus and Loki data sources are provisioned automatically. Find the dashboards under **Dashboards → Assessment**. The app is available at <http://localhost:8080/>.

Only Grafana is host-published by the monitoring Compose stack. Alloy reads the local Docker socket to collect container logs.

Stop both stacks without deleting their named data volumes:

```bash
docker compose -f docker-compose.monitoring.yml down
docker compose down
```

Provisioned dashboards are stored in `monitoring/grafana/dashboards/`:

### Application Overview

![Application Overview dashboard](docs/screenshots/application-overview.png)

### Host Overview

![Host Overview dashboard](docs/screenshots/host-overview.png)

Node Exporter reports metrics for Docker Desktop's Linux VM, not the native Windows host.

### Container Overview

![Container Overview dashboard](docs/screenshots/container-overview.png)


## Step 6: Linux System Health Script

Warning defaults are disk 80%, CPU 90%, and memory 85%; warning thresholds can be changed with `--disk`, `--cpu`, and `--mem`. Fixed critical thresholds are disk 95%, CPU 98%, and memory 95%. Exit codes are `0` for healthy, `1` for warning, and `2` for critical or collection/logging errors. Logs rotate at 1 MiB to a `.1` backup.

The example `scripts/system-health.cron.example` runs the script every five minutes.

### Run and validate locally

On Linux or WSL, from the repository root:

```bash
bash scripts/system_health.sh
bash scripts/system_health.sh --json --log-file /tmp/health.jsonl
jq . /tmp/health.jsonl
shellcheck scripts/system_health.sh
```


### Install the cron schedule on Linux

The example installs the script under `/usr/local/sbin` and writes reports to `/var/log/system-health/`:

```bash
sudo systemctl enable --now cron
sudo install -D -m 0755 scripts/system_health.sh /usr/local/sbin/system_health.sh
sudo install -d -m 0750 /var/log/system-health
sudo crontab scripts/system-health.cron.example
sudo crontab -l
```

The cron service must be running; in WSL, the distribution must remain running for scheduled jobs to execute.

