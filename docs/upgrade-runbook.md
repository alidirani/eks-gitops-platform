# Upgrading Kubernetes

EKS supports in-place upgrades one minor version at a time. Do staging first, let it run for a few days, then prod.

## Before

1. Read the [EKS release notes](https://docs.aws.amazon.com/eks/latest/userguide/kubernetes-versions.html) for the target version.
2. Find manifests and charts that use APIs the new version removes: `kubent` or `pluto detect-all-in-cluster`. Fix them in Git first.
3. Check that the pinned Helm charts in `terraform/modules/eks-addons/main.tf` support the new version (Karpenter, Istio and the load balancer controller publish a compatibility matrix). Bump them in a separate pull request.
4. Check the cluster's upgrade insights: `aws eks list-insights --cluster-name <cluster>`.

## Upgrade

1. **Control plane.** Set `kubernetes_version` in `envs/<env>.tfvars` of the cluster stack and apply. Takes about 10 minutes; workloads keep running.
2. **Add-ons.** The same apply moves the managed add-ons (VPC CNI, CoreDNS, kube-proxy, Pod Identity agent, EBS CSI, metrics-server) to the newest version for the new Kubernetes version.
3. **System nodes.** The managed node group rolls one node at a time (`max_unavailable = 1`); PodDisruptionBudgets keep add-ons available.
4. **Workload nodes.** With `ami_alias = "al2023@latest"`, Karpenter sees the nodes have drifted and replaces them gradually, respecting PodDisruptionBudgets. In prod, where the alias is pinned, set it to the new AMI version and apply the platform stack.

## Check

- `kubectl get nodes -o wide`: every node on the new version.
- Argo CD: every application `Synced` and `Healthy`.
- Grafana "Service overview": no rise in 5xx or latency.

## When in-place is too risky: blue/green cluster

For a jump over several versions or a major networking change, build a second cluster and move traffic.

1. Apply the cluster stack with a new name (`acme-prod-b`) in the same VPC, then the platform stack for it. Argo CD on the new cluster syncs the same Git repository, so it ends up running the same workloads.
2. Stateful parts need a plan of their own. NATS streams can be mirrored to the new cluster, or the producers drained first; the database stays outside the cluster and is shared.
3. Move traffic at the DNS layer with weighted records (10%, 50%, 100%), watching errors at each step.
4. Keep the old cluster running for a day, then destroy its platform stack, then its cluster stack.
