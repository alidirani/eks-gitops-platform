# Secrets to create

Nothing secret lives in Git or in Terraform state. Create these in AWS Secrets Manager before the platform stack, all under the cluster's prefix: External Secrets can read `<cluster>/*` and nothing else.

| Secret | Keys | Used by |
| --- | --- | --- |
| `<cluster>/grafana-admin` | `username`, `password` | Grafana's admin login |
| `<cluster>/argocd-github-app` | `appId`, `installationId`, `privateKey` | Argo CD reading the GitOps repository |
| `<cluster>/api` | your app's settings, one key per variable | the `api` service (`envFrom`) |
| `<cluster>/db-migrations` | `DATABASE_URL` | the migrations Job |
| `<cluster>/nats` | `sys`, `publisher`, `consumer`, `admin` | NATS accounts and the stream job |

The database master password is not in this list: RDS creates and rotates it in its own secret (`database_master_secret_arn` output of the cluster stack). Create a separate application user for each service, with only the grants it needs, and put its URL in the service's secret.

## Create them

```bash
cluster=acme-staging

aws secretsmanager create-secret --name "$cluster/grafana-admin" \
  --secret-string "{\"username\":\"admin\",\"password\":\"$(openssl rand -base64 24)\"}"

aws secretsmanager create-secret --name "$cluster/argocd-github-app" \
  --secret-string "$(jq -n --arg id 123456 --arg inst 7890123 --rawfile key app.private-key.pem \
    '{appId: $id, installationId: $inst, privateKey: $key}')"

aws secretsmanager create-secret --name "$cluster/nats" \
  --secret-string "$(jq -n --arg a "$(openssl rand -hex 24)" --arg b "$(openssl rand -hex 24)" \
    --arg c "$(openssl rand -hex 24)" --arg d "$(openssl rand -hex 24)" \
    '{sys: $a, publisher: $b, consumer: $c, admin: $d}')"
```

## The GitHub App for Argo CD

Create a GitHub App with read-only **Contents** and **Metadata** permissions, install it on the GitOps repository only, and download its private key. Unlike a personal access token or a user's password, it belongs to no person, has the narrowest scope, and its tokens expire within an hour.

## Rotating

Update the secret in Secrets Manager. External Secrets refreshes it within its `refreshInterval` (30 minutes for app secrets, 1 hour for the rest); restart the pods that read it at startup (`kubectl rollout restart deployment/api -n apps`).
