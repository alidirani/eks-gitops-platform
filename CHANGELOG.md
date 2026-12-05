# Changelog

## v0.1.0 — 2026-12-05

First release.

- Terraform modules: network, EKS, add-ons, Aurora PostgreSQL, API Gateway; two stacks (cluster, platform) with staging and prod variables.
- Add-ons: Karpenter (Graviton, Spot in non-prod), AWS Load Balancer Controller, Istio with public and internal ALBs, External Secrets, Argo CD (+ Image Updater), kube-prometheus-stack, Loki, Grafana Alloy, KEDA, VPA, cert-manager; all with EKS Pod Identity.
- GitOps: app of apps, ApplicationSet per environment, two example services, dbmate migrations hook, NATS JetStream, Grafana dashboard, VPA recommendations.
- Scripts: overlay validation (kustomize + kubeconform), image bump, staging-before-prod promotion check.
- CI: 11 Terraform tests, TFLint, Trivy, kubeconform, actionlint, shellcheck, 8 script tests.
