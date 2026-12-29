# iamjossi-bank: Multi-Cloud Failover

A stateless bank demo running active-passive across AWS(primary) and GCP(standby), with DNS failover, cloud native secrets, cloud-neutral auth and database, and
OpenTelemetry observability into Grafana Cloud. Built entirely with
Terraform. One `terraform apply` provisions both clouds; one
`terraform destroy` removes everything with no orphan resources.

Live demo destroyed after testing to avoid idle cost. Screenshots below show measured failover and failback.

## Architecture
![Architecture](iamjossi-bank/docs/architecture.jpg)



## Design choices:

- **Stateless app** so either cloud can serve traffic with no session loss
- **Cloud-neutral dependencies**: Auth0 and MongoDB Atlas sit outside both
  clouds, so failover needs no data replication
- **Private origins**: ECS tasks in private subnets behind the ALB;
  Cloud Run ingress restricted to the load balancer. Direct origin access
  is blocked on both sides
- **Secrets** in AWS Secrets Manager and GCP Secret Manager.
- **Observability**: OpenTelemetry traces, metrics and logs from both
  clouds into one Grafana dashboard (traffic by cloud, p95 latency,
  5xx rate, correlated logs/traces)

## Stack

| Layer | AWS | GCP |
|---|---|---|
| Compute | ECS Fargate | Cloud Run |
| Edge | ALB, WAF, ACM | External LB, Google-managed cert |
| Registry | ECR | Artifact Registry |
| Secrets | Secrets Manager | Secret Manager |
| DNS | Route 53 failover + health check | secondary A record target |

Shared: Auth0, MongoDB Atlas, Grafana Cloud, Docker, Terraform.

## Security, Scalability, Availability

### Security
- AWS WAF in front of the ALB; GCP Cloud Run ingress restricted to the load balancer only, direct origin access returns 403
- ECS tasks run in private subnets, no public IPs
- TLS everywhere: ACM on AWS, Google-managed certificate on GCP
- Secrets in AWS Secrets Manager and GCP Secret Manager, never in code or images
- Auth0 authentication with verified-email enforcement; API audience validated on every request
- Idempotency keys on transfers prevent double debit on retries or during failover
- Database access restricted by Atlas IP access list

### Scalability
- Stateless containers on ECS Fargate and Cloud Run; ECS scales by increasing desired_count, Cloud Run autoscales and scales to zero when idle
- Load balancers on both clouds distribute traffic across instances and zones
- Shared MongoDB Atlas ledger, so scaling either cloud needs no data migration

### High Availability
- Active-passive across two clouds: AWS eu-west-2 primary, GCP europe-west2 standby
- Route 53 health checks every 10 seconds, failover after 3 failures, 60 second DNS TTL
- Measured failover: traffic moved to GCP within minutes of draining AWS, failback automatic on recovery (screenshots below)
- Cloud-neutral Auth0 and Atlas mean no replication lag during switch over

## Known limits: 
DNS failover RTO is minutes not seconds, Atlas and Auth0 are shared dependencies, one region per cloud.

## Failover test

To begin, watch DNS and which cloud is serving, timestamped: it should show AWS

```bash
while true; do
  echo "$(date +%H:%M:%S) $(dig +short bank.iamjossi.com | head -1) $(curl -s https://bank.iamjossi.com/health)"
  sleep 5
done
```

Trigger failover by draining the primary:

```bash
aws ecs update-service --region eu-west-2 \
  --cluster iamjossi-bank-dev --service iamjossi-bank-dev \
  --desired-count 0
```

Route 53 health check fails, DNS flips to the GCP load balancer and `/health` starts returning `"cloud":"GCP"`.

### Measured result
![Failover: AWS drained, GCP picks up](iamjossi-bank/docs/failover.png)



To verify, watch DNS and which cloud is serving, timestamped:

```bash
while true; do
  echo "$(date +%H:%M:%S) $(dig +short bank.iamjossi.com | head -1) $(curl -s https://bank.iamjossi.com/health)"
  sleep 5
done
```


## Failback test

Restore the primary:

```bash
aws ecs update-service --region eu-west-2 \
  --cluster iamjossi-bank-dev --service iamjossi-bank-dev \
  --desired-count 1
```

Once the health check passes, Route 53 returns traffic to AWS and
`/health` reports `"cloud":"AWS"` again. 

### Measured result
![Failback: AWS restored](iamjossi-bank/docs/failback.png)


To verify, watch DNS and which cloud is serving, timestamped:

```bash
while true; do
  echo "$(date +%H:%M:%S) $(dig +short bank.iamjossi.com | head -1) $(curl -s https://bank.iamjossi.com/health)"
  sleep 5
done
```


## Cost Implication 

Idle cost is the price of failover readiness, about $95/month with both clouds up:

| Item | Approx / month |
|---|---|
| AWS NAT gateway | $33 |
| AWS ALB | $18 |
| GCP external load balancer | $18 |
| ECS Fargate, 1 small task | $15 |
| WAF, Route 53, registries | $10 |
| Cloud Run | ~$0, scales to zero |
| Atlas, Auth0, Grafana Cloud | $0 free tiers |

NAT is the biggest line and a deliberate tradeoff: private ECS subnets need it to reach Atlas, Auth0 and Grafana, which VPC endpoints cannot replace. Everything is destroyable, so the project only bills while demoing.


## Future work/Improvements

- Direct VPC egress + Cloud NAT static IP on GCP
- Cloud Armor policy mirroring the AWS WAF rules
- Active-active with global load balancing instead of DNS failover
- Multi-region database with automated promotion
- CI/CD pipeline for application updates.

# How it was built

## Prerequisites
- AWS Account
- GCP Account
- Terraform
- Route 53  (Domain name)
- MongoDB Atlas Account
- Auth0 Account  (verify email account)
- Grafana Cloud Account

### 1. Created and cloned this repository
After cloning this repository, changed directory into the repository and created a new directory; Terraform-Bootstrap.

```bash
cd Terraform-Bootstrap
```
Then

```bash
terraform init
terraform apply -auto-approve
```

This creates an S3 bucket to be used as Terraform state backend

### 2. MongoDB Atlas
- In MongoDB Atlas, in organisation access, under Applications,  under API keys, added my current IP address to the access list.

### 3. Docker Build and Registries First
Changed directory

```bash
cd ..
cd iamjossi-bank
```
Then migrated state to the S3 bucket

```bash
terraform init -migrate-state
```

Built the docker image

```bash
docker build -t iamjossi-bank:logs3 ./app
```

Created registries first, because ECS and Cloud Run need an image to pull:

```bash
terraform apply -auto-approve \
  -target=module.compute_aws.aws_ecr_repository.app \
  -target=module.compute_gcp.google_artifact_registry_repository.app
```

### 4. Pushed image to both registries

```bash
ECR=619079039577.dkr.ecr.eu-west-2.amazonaws.com
aws ecr get-login-password --region eu-west-2 | docker login --username AWS --password-stdin $ECR
docker tag iamjossi-bank:logs3 $ECR/iamjossi-bank:latest
docker push $ECR/iamjossi-bank:latest
GAR=europe-west2-docker.pkg.dev/project-994cc803-9302-4386-84e/iamjossi-bank/app
docker tag iamjossi-bank:logs3 $GAR:latest
docker push $GAR:latest
```

### 5. Everything else
```bash
terraform apply -auto-approve
```

### 6. Verified 
Opened browser to 
```bash
https://bank.iamjossi.com 
```

### 7. Observability: Grafana Cloud Dashboard

Dashboards > New > Import, uploaded `grafana-dashboard.json` and dashboard comes to life

### 8. Destroy
Destroyed after testing

```bash
terraform destroy -auto-approve
```