# Connector catalog

Official vendor MCP servers, keyed by the project signals that suggest
them. Compiled December 2026. Endpoints and commands change, so always
take the current setup from the docs link (SKILL.md step 4); the "Kind"
column is only a hint.

Already provided by the dsg-ai-tools plugin, so never suggest adding
them: **GitHub** (any GitHub repo), **SonarQube**
(`sonar-project.properties`, a Sonar scanner in CI), **Docker Hub**
(Dockerfiles, compose files) and **Kubernetes** (manifests, Helm,
Kustomize; any cluster, including the managed ones below). For those,
point out setup the user hasn't done yet instead: a `dockerhub_token`
for private repositories, or a kubeconfig.

## Trackers, docs and errors

| Signals | Connector | Docs | Kind |
|---|---|---|---|
| `sentry-sdk`, `@sentry/*`, `SENTRY_DSN` | Sentry | https://docs.sentry.io/product/sentry-mcp/ | hosted, OAuth |
| `ENG-123`-style keys with linear.app links | Linear | https://linear.app/docs/mcp | hosted, OAuth |
| `PROJ-123` keys, atlassian.net links (Jira, Confluence) | Atlassian Rovo MCP | https://support.atlassian.com/atlassian-rovo-mcp-server/docs/getting-started-with-the-atlassian-remote-mcp-server/ | hosted, OAuth |
| notion.so links in docs | Notion | https://developers.notion.com/docs/mcp | hosted, OAuth |

## Cloud and platforms

| Signals | Connector | Docs | Kind |
|---|---|---|---|
| `boto3`, `@aws-sdk/*`, Terraform `aws` provider, CDK | AWS MCP servers (pick the one for the services used) | https://github.com/awslabs/mcp | local, AWS credentials |
| `wrangler.toml`, `@cloudflare/*` | Cloudflare | https://github.com/cloudflare/mcp-server-cloudflare | hosted, OAuth |
| `vercel.json`, `.vercel/` | Vercel | https://vercel.com/docs/mcp | hosted, OAuth |
| `@supabase/*`, `supabase/` folder | Supabase | https://supabase.com/docs/guides/getting-started/mcp | hosted, OAuth |
| `stripe` SDK, `STRIPE_*` vars | Stripe | https://docs.stripe.com/mcp | hosted, OAuth or restricted key |
| Azure SDKs, .NET projects | Microsoft Learn docs | https://github.com/MicrosoftDocs/mcp | hosted, no auth |
| `transformers`, `huggingface_hub`, `datasets` | Hugging Face | https://huggingface.co/docs/hub/agents-mcp | hosted, token optional |

## Managed Kubernetes

Suggest these only on top of the plugin's Kubernetes server, for what it
can't do: the cloud's own cluster management, node pools, upgrades and
cloud logs.

| Signals | Connector | Docs | Kind |
|---|---|---|---|
| AKS: `az aks` in scripts, Bicep/Terraform `azurerm_kubernetes_cluster` | AKS MCP (Microsoft) | https://github.com/Azure/aks-mcp | local, Azure login |
| GKE: `gcloud container` in scripts, Terraform `google_container_cluster` | GKE MCP (Google) | https://github.com/GoogleCloudPlatform/gke-mcp | local, gcloud login |
| EKS: `eksctl` config, Terraform `aws_eks_cluster`, CDK `aws-eks` | Amazon EKS MCP (AWS) | https://awslabs.github.io/mcp/servers/eks-mcp-server | local, AWS credentials |

## Data and observability

Suggest a read-only database user for any database connector.

| Signals | Connector | Docs | Kind |
|---|---|---|---|
| Postgres, MySQL, SQL Server, SQLite, BigQuery and other SQL drivers or compose services | MCP Toolbox for Databases (Google) | https://github.com/googleapis/genai-toolbox | local, DB credentials |
| `redis` client or compose service | Redis | https://github.com/redis/mcp-redis | local, connection URL |
| `pymongo`, `mongodb` driver or compose service | MongoDB | https://github.com/mongodb-js/mongodb-mcp-server | local, connection string |
| Grafana dashboards, Prometheus, Loki config | Grafana | https://github.com/grafana/mcp-grafana | local, service account token |

## Development

| Signals | Connector | Docs | Kind |
|---|---|---|---|
| A web UI, or `playwright`/`@playwright/test` | Playwright (drive a real browser) | https://github.com/microsoft/playwright-mcp | local, no auth |
| Heavy use of third-party libraries whose APIs change often | Context7 (current library docs) | https://github.com/upstash/context7 | hosted or local, key optional |
| Many containers or MCP servers to run locally | Docker MCP Gateway | https://github.com/docker/mcp-gateway | local, Docker |

For anything else, use the official registry search described in
SKILL.md step 3.
