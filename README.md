# eks-gitops-platform

[![ci](https://github.com/alidirani/eks-gitops-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/alidirani/eks-gitops-platform/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A production EKS platform run through Git. Terraform builds the AWS side and installs the cluster add-ons; Argo CD deploys everything else from this repository; a merge is a deploy.

It is the platform I built and ran for a multi-service product, rewritten as a generic template and hardened on the way (see [what was hardened](#security-what-was-hardened)). Two example services, database migrations and a NATS JetStream cluster show how real workloads fit in.

## What you get

| Layer | Built with |
| --- | --- |
| Network | VPC across 3 AZs, private subnets for everything, NAT per AZ in prod (one in non-prod), subnets tagged so load balancers and nodes find them without hardcoded IDs |
| Cluster | EKS with a private API endpoint, access entries instead of `aws-auth`, KMS-encrypted secrets, control-plane logs, a small Graviton system node group |
| Nodes | Karpenter: Graviton or x86 by price, Spot in non-prod, consolidation of idle capacity |
| Ingress | Two ALBs, each in front of its own Istio gateway: public (internet, or only Cloudflare) and internal (VPN only, for Argo CD and Grafana) |
| Public API | Optional API Gateway HTTP API reaching the internal ALB over a VPC link, with a JWT authorizer per route |
| Delivery | Argo CD app of apps, an ApplicationSet that turns every overlay folder into an Application, PR-based promotion to prod |
| Secrets | External Secrets syncing from AWS Secrets Manager, scoped to the cluster's own prefix |
| Data | Aurora PostgreSQL (Serverless v2 or provisioned), private, reachable only from the cluster, password owned by RDS |
| Messaging | NATS JetStream: one node in staging, a 3-node TLS cluster in prod, per-client subject permissions |
| Observability | Prometheus, Alertmanager, Grafana, Loki with Grafana Alloy; a service dashboard built on Istio metrics |
| Autoscaling | HPA in prod, VPA recommendations, KEDA ready for event-driven scaling |

## Architecture

```mermaid
flowchart LR
    users((Users)) --> cf[Cloudflare<br/>optional]
    cf --> palb[Public ALB<br/>TLS, ACM]
    vpn((VPN)) --> ialb[Internal ALB]
    apigw[API Gateway<br/>JWT] -- VPC link --> ialb
    palb --> pgw[Istio public gateway]
    ialb --> igw[Istio internal gateway]
    pgw --> svc[Services<br/>Karpenter nodes]
    igw --> svc
    igw --> tools[Argo CD, Grafana]
    svc --> db[(Aurora PostgreSQL)]
    svc --> nats[NATS JetStream]
    git[(This repository)] -- sync --> argo[Argo CD]
    argo --> svc
    sm[Secrets Manager] -- External Secrets --> svc
```

## Layout

```
terraform/
  modules/
    network/       VPC, subnets tagged for ALBs and Karpenter, NAT, S3 endpoint, flow logs
    eks/           cluster, access entries, KMS, system node group, managed add-ons
    eks-addons/    Karpenter, load balancer controller, Istio + ALBs, External Secrets,
                   Argo CD, Prometheus/Grafana/Loki/Alloy, KEDA, VPA, cert-manager
    rds/           Aurora PostgreSQL
    api-gateway/   HTTP API -> VPC link -> internal ALB
  stacks/
    cluster/       stack 1: network + EKS + database          (envs/staging.tfvars, envs/prod.tfvars)
    platform/      stack 2: add-ons + optional API Gateway
gitops/
  apps/<env>/      what Argo CD runs in each environment (ApplicationSet + platform apps)
  base/<service>/  Deployment, Service, ServiceAccount, ExternalSecret, VirtualService, ServiceMonitor, PDB
  overlays/<env>/<service>/   image tag, hosts, secrets key, HPA in prod
  platform/        NATS JetStream, Grafana dashboards, VPA
scripts/           validate-gitops.sh, bump-image.sh, check_promotion.py
examples/          release workflow for application repos, migrations image
docs/              secrets to create, upgrade runbook
```

Two stacks, because Terraform can't configure the Kubernetes providers until the cluster exists. Each environment is a variables file, not a copy of the code.

## How a change reaches production

1. A merge in an application repository builds a multi-arch image, scans it, pushes it to ECR, and commits the new tag to `gitops/overlays/staging/<service>` ([`examples/app-release.yml`](examples/app-release.yml)).
2. Argo CD sees the commit and deploys staging. Database migrations run as a sync hook.
3. To promote, open a pull request that sets the same tag in `gitops/overlays/prod/<service>`. CI refuses it if that tag never ran in staging (`scripts/check_promotion.py`).
4. Merge, and Argo CD deploys prod. Rolling back is reverting the commit.

## Get started

You need Terraform 1.10+, the AWS CLI, an ACM certificate for your public and internal domains, an S3 bucket for state, and a VPN whose clients can reach the VPC.

```bash
# 1. Network, cluster and database
cd terraform/stacks/cluster
terraform init -backend-config=envs/staging.backend.hcl
terraform apply -var-file=envs/staging.tfvars

# 2. The secrets in docs/secrets.md, under the prefix "<cluster>/"

# 3. Add-ons, Argo CD and the root application
cd ../platform
terraform init -backend-config=envs/staging.backend.hcl
terraform apply -var-file=envs/staging.tfvars

# 4. Point DNS at the two ALBs (names: <cluster>-public, <cluster>-internal)
# 5. Optional: set api_gateway in envs/<env>.tfvars and apply the platform stack again
```

Replace `https://github.com/acme/eks-gitops-platform.git` in `gitops/apps/` and the `acme-*` names with yours.

## Security: what was hardened

Compared with the setup this was drawn from, and with most EKS starters:

| Area | Choice |
| --- | --- |
| Kubernetes API | Private endpoint by default; a public one only for listed networks, and `0.0.0.0/0` is refused by validation |
| Cluster access | Access entries managed in IAM; Terraform's caller gets no hidden admin grant |
| AWS permissions for pods | EKS Pod Identity for every add-on; no node-role permissions leak to pods |
| Secrets | Envelope-encrypted with a customer KMS key; External Secrets may read only `<cluster>/*`; nothing secret in Git or Terraform state |
| Argo CD | Reachable only on the VPN; reads Git with a GitHub App, not a person's credentials |
| Ingress | Internal ALB limited to VPN ranges (validation refuses the internet); public ALB can be limited to Cloudflare's ranges; TLS 1.3 policy; invalid headers dropped |
| Database | Private subnets, reachable only from the cluster's security group, TLS forced, customer KMS key, RDS-managed rotating password, deletion protection in prod |
| Workloads | Non-root, read-only root filesystem, all capabilities dropped, seccomp, spread across AZs, PodDisruptionBudgets |
| Network | NetworkPolicy enforcement turned on in the VPC CNI; NATS accepts clients only from the apps namespace |
| NATS | No passwords in config: injected from Secrets Manager at runtime; TLS and per-client subject permissions in prod |
| Supply chain | Every GitHub Action pinned to a commit SHA; tool downloads checked against release checksums; images scanned before push |

## Cost

Rough eu-west-1 list prices for an idle staging environment, before your workloads:

| Item | About / month |
| --- | ---: |
| EKS control plane | $73 |
| 2 × t4g.large system nodes | $98 |
| Aurora Serverless v2 at its 0.5 ACU floor | $45 |
| 1 NAT gateway | $35 |
| 2 ALBs | $35 |
| Public IPv4 addresses, EBS volumes for metrics and logs, KMS keys | $25 |
| **Total** | **about $310** |

Workloads then run on Karpenter nodes, on Spot in non-prod. Prod adds a NAT gateway per AZ, a database reader and on-demand nodes; its cost depends mostly on database size.

## Tests and CI

Every pull request runs:

- `terraform fmt`, `validate` on every module and stack, and **11 Terraform tests** with mocked providers (no AWS account): private endpoint and KMS by default, `0.0.0.0/0` refused, Spot only in non-prod, External Secrets scoped to the cluster, database protections by tier.
- **TFLint** with the AWS ruleset and a **Trivy** scan of Terraform and Kubernetes manifests (fails on HIGH or CRITICAL).
- **kustomize build** of every overlay and **kubeconform** against Kubernetes and CRD schemas (Argo CD, Istio, External Secrets, Prometheus Operator, cert-manager, VPA): 51 resources, strict.
- The **promotion check**, **shellcheck**, **actionlint**, and **8 script tests** run on throwaway git repositories.

## Upgrades

[`docs/upgrade-runbook.md`](docs/upgrade-runbook.md): in-place minor upgrades (control plane, add-ons, system nodes, Karpenter drift), and a blue/green cluster for the risky ones.

## License

MIT. Built by [Ali Dirani](https://github.com/alidirani), DevOps / Platform Engineer. I build and run Kubernetes platforms like this one for teams moving to EKS.
