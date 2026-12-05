# Two ways in, each an ALB in front of its own Istio gateway:
#   public:   internet (or only Cloudflare) -> public ALB -> istio-ingressgateway-public
#   internal: VPN -> internal ALB -> istio-ingressgateway-internal (ArgoCD, Grafana, internal APIs)
# TLS ends at the ALB with the ACM certificate; Istio routes by Host header.

locals {
  gateway_definitions = {
    public = {
      scheme  = "internet-facing"
      domain  = var.domains.public
      cidrs   = var.public_ingress_cidrs
      ports   = "[{\"HTTP\": 80}, {\"HTTPS\": 443}]"
      https   = true # redirect HTTP to HTTPS
      max_rep = local.is_prod ? 6 : 2
    }
    # The internal ALB also serves plain HTTP inside the VPC, for the API Gateway VPC link.
    internal = {
      scheme  = "internal"
      domain  = var.domains.internal
      cidrs   = concat(var.internal_ingress_cidrs, [data.aws_vpc.this.cidr_block])
      ports   = "[{\"HTTP\": 80}, {\"HTTPS\": 443}]"
      https   = false
      max_rep = local.is_prod ? 3 : 2
    }
  }
  gateways = { for name, gateway in local.gateway_definitions : name => gateway if var.addons.istio }
}

resource "helm_release" "istio_base" {
  count = var.addons.istio ? 1 : 0

  name             = "istio-base"
  namespace        = "istio-system"
  create_namespace = true
  repository       = "https://istio-release.storage.googleapis.com/charts"
  chart            = "base"
  version          = local.chart_versions.istio
}

resource "helm_release" "istiod" {
  count = var.addons.istio ? 1 : 0

  name       = "istiod"
  namespace  = "istio-system"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "istiod"
  version    = local.chart_versions.istio
  wait       = true

  values = [yamlencode({
    pilot = {
      autoscaleMin = local.replicas
      nodeSelector = { "node-role" = "system" }
    }
    meshConfig = {
      accessLogFile     = "/dev/stdout"
      accessLogEncoding = "JSON"
    }
  })]

  depends_on = [helm_release.istio_base]
}

resource "helm_release" "gateway" {
  for_each = local.gateways

  name       = "istio-ingressgateway-${each.key}"
  namespace  = "istio-system"
  repository = "https://istio-release.storage.googleapis.com/charts"
  chart      = "gateway"
  version    = local.chart_versions.istio
  wait       = true

  values = [yamlencode({
    service = { type = "ClusterIP" }
    autoscaling = {
      enabled     = true
      minReplicas = local.replicas
      maxReplicas = each.value.max_rep
    }
    resources = {
      requests = { cpu = "100m", memory = "128Mi" }
      limits   = { memory = "512Mi" }
    }
  })]

  depends_on = [helm_release.istiod]
}

resource "kubectl_manifest" "gateway" {
  for_each = local.gateways

  yaml_body = yamlencode({
    apiVersion = "networking.istio.io/v1"
    kind       = "Gateway"
    metadata   = { name = each.key, namespace = "istio-system" }
    spec = {
      selector = { app = "istio-ingressgateway-${each.key}" }
      servers = [{
        port  = { number = 80, name = "http", protocol = "HTTP" }
        hosts = [each.value.domain, "*.${each.value.domain}"]
      }]
    }
  })

  depends_on = [helm_release.gateway]
}

# Security groups the ALBs use. The controller adds the rules from each ALB to the pods.
resource "aws_security_group" "alb" {
  for_each = local.gateways

  name_prefix = "${var.cluster_name}-${each.key}-alb-"
  description = "${title(each.key)} ALB of ${var.cluster_name}"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.cluster_name}-${each.key}-alb" })

  lifecycle {
    create_before_destroy = true
  }
}

locals {
  alb_ingress_rules = merge([
    for gateway, g in local.gateways : {
      for pair in setproduct(g.cidrs, [80, 443]) : "${gateway}|${pair[0]}|${pair[1]}" => {
        gateway = gateway
        cidr    = pair[0]
        port    = pair[1]
      }
    }
  ]...)
}

# The public ALB must accept traffic from its allowed networks (the internet by default).
# trivy:ignore:AVD-AWS-0107
resource "aws_vpc_security_group_ingress_rule" "alb" {
  for_each = local.alb_ingress_rules

  security_group_id = aws_security_group.alb[each.value.gateway].id
  description       = "HTTP(S) from allowed networks"
  cidr_ipv4         = each.value.cidr
  ip_protocol       = "tcp"
  from_port         = each.value.port
  to_port           = each.value.port
}

resource "aws_vpc_security_group_egress_rule" "alb" {
  for_each = local.gateways

  security_group_id = aws_security_group.alb[each.key].id
  description       = "To pods inside the VPC"
  cidr_ipv4         = data.aws_vpc.this.cidr_block
  ip_protocol       = "-1"
}

resource "kubectl_manifest" "alb_ingress" {
  for_each = local.gateways

  yaml_body = yamlencode({
    apiVersion = "networking.k8s.io/v1"
    kind       = "Ingress"
    metadata = {
      name      = "${each.key}-alb"
      namespace = "istio-system"
      annotations = merge({
        "alb.ingress.kubernetes.io/load-balancer-name"                  = "${var.cluster_name}-${each.key}"
        "alb.ingress.kubernetes.io/scheme"                              = each.value.scheme
        "alb.ingress.kubernetes.io/target-type"                         = "ip"
        "alb.ingress.kubernetes.io/listen-ports"                        = each.value.ports
        "alb.ingress.kubernetes.io/certificate-arn"                     = var.certificate_arn
        "alb.ingress.kubernetes.io/ssl-policy"                          = "ELBSecurityPolicy-TLS13-1-2-2021-06"
        "alb.ingress.kubernetes.io/security-groups"                     = aws_security_group.alb[each.key].id
        "alb.ingress.kubernetes.io/manage-backend-security-group-rules" = "true"
        "alb.ingress.kubernetes.io/healthcheck-port"                    = "15021"
        "alb.ingress.kubernetes.io/healthcheck-path"                    = "/healthz/ready"
        "alb.ingress.kubernetes.io/load-balancer-attributes"            = "idle_timeout.timeout_seconds=${var.alb_idle_timeout},routing.http.drop_invalid_header_fields.enabled=true"
        "alb.ingress.kubernetes.io/target-group-attributes"             = "deregistration_delay.timeout_seconds=30"
      }, each.value.https ? { "alb.ingress.kubernetes.io/ssl-redirect" = "443" } : {})
    }
    spec = {
      ingressClassName = "alb"
      defaultBackend = {
        service = { name = "istio-ingressgateway-${each.key}", port = { number = 80 } }
      }
    }
  })

  depends_on = [helm_release.lbc, helm_release.gateway]
}
