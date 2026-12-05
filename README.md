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

### Image publishing and EC2 deployment

On pushes to `main`, `.github/workflows/deploy.yml`:

- Authenticates to AWS through GitHub OIDC and the `staging` GitHub Environment; no long-lived AWS access keys are stored in GitHub.
- Builds and pushes `linux/amd64` and `linux/arm64` images to ECR with GitHub Actions layer caching.
- Tags images with the commit SHA and a unique SemVer prerelease tag, such as `0.1.0-build.42.1`. The unique tags work with the ECR repository’s immutable-tag setting.
- Uses SSM to run `scripts/deploy_ec2.sh` on the staging instance. The script checks `/health` locally and restores the previous image if the new deployment fails.

Configure these **repository environment variables** in GitHub under **Settings → Environments → staging**:

| Variable | Value |
| --- | --- |
| `AWS_ROLE_ARN` | Terraform output `github_actions_role_arn` |
| `AWS_REGION` | AWS region for the deployment |
| `ECR_REPOSITORY` | Full ECR repository URL |
| `EC2_INSTANCE_ID` | Terraform output `app_instance_id` |

Restrict the `staging` environment to deployments from `main`.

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

 ## Step 4: Kubernetes Deployment

The application is deployed to a local Minikube cluster in the `devops-assessment` namespace. The manifests are in `k8s/`.

### Deploy locally

Prerequisites: Docker, Minikube, and `kubectl`.

```bash
minikube start --driver=docker
minikube image load devops-assessment-service:0.1.0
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

The HPA scales the Deployment between 2 and 5 replicas when average CPU utilization exceeds 70% of the requested CPU. Minikube's metrics-server addon provides the Metrics API:

```bash
minikube addons enable metrics-server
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


For production, I would run the app on Amazon EKS, expose it through an ingress/load balancer, store secrets in AWS Secrets Manager, and enable node autoscaling. I would use EKS IAM roles for service accounts so pods receive only the AWS permissions they need.
## Step 5: Monitoring and Observability

The local monitoring stack uses Prometheus, Grafana, Loki, Grafana Alloy, Node Exporter, and cAdvisor. Grafana is available at `http://localhost:3000`; only Grafana is published to the host. Prometheus retains metrics for 15 days, and Loki retains logs for 7 days.

Provisioned dashboards are stored in `monitoring/grafana/dashboards/`:

### Application Overview

![Application Overview dashboard](docs/screenshots/application-overview.png)

### Host Overview

![Host Overview dashboard](docs/screenshots/host-overview.png)

Node Exporter reports metrics for Docker Desktop's Linux VM, not the native Windows host.

### Container Overview

![Container Overview dashboard](docs/screenshots/container-overview.png)

### Investigating an HTTP error spike

1. Generate a small number of test 404 responses:

   ```bash
   for i in {1..20}; do
     curl -s -o /dev/null http://localhost:8080/not-found
   done
   ```

2. In Grafana, open **Application Overview** and inspect the request-rate and HTTP-error panels over the same time range.

3. In **Explore**, select Loki and query `{job="docker"}`. Find the assessment app’s container logs around the test time and inspect the corresponding request entries.

4. Compare the observed error rate with the `AssessmentAppErrorRateHigh` alert rule in `monitoring/prometheus/rules/assessment-app.yml`. The alert fires when the error rate exceeds 5% for 5 minutes.

## Step 6: Linux System Health Script

Warning defaults are disk 80%, CPU 90%, and memory 85%; warning thresholds can be changed with `--disk`, `--cpu`, and `--mem`. Fixed critical thresholds are disk 95%, CPU 98%, and memory 95%. Exit codes are `0` for healthy, `1` for warning, and `2` for critical or collection/logging errors. Logs rotate at 1 MiB to a `.1` backup.

The example `scripts/system-health.cron.example` runs the script every five minutes.