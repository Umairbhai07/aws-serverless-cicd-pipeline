# pulse-api: serverless CI/CD on AWS

**pulse-api** is a lightweight Python status and metadata API, packaged as a Docker image and shipped to AWS by a GitHub Actions pipeline. Every push to `main` is tested, built, pushed to Amazon ECR and rolled out to AWS Lambda, with **no AWS keys stored in GitHub** (the pipeline signs in through OIDC).

[![CI](https://github.com/Umairbhai07/aws-serverless-cicd-pipeline/actions/workflows/ci.yml/badge.svg)](https://github.com/Umairbhai07/aws-serverless-cicd-pipeline/actions/workflows/ci.yml)
[![Deploy](https://github.com/Umairbhai07/aws-serverless-cicd-pipeline/actions/workflows/deploy.yml/badge.svg)](https://github.com/Umairbhai07/aws-serverless-cicd-pipeline/actions/workflows/deploy.yml)

## Highlights

- **Docker:** multi-stage build, small slim base, non-root user, health check, read-only root filesystem at runtime. One image runs locally, on Lambda and on Kubernetes.
- **CI:** lint (Ruff, Hadolint), unit tests (pytest), image build and a container smoke test on every pull request.
- **CD:** on `main`, build the image, push it to ECR with an immutable tag, update the Lambda function, then smoke-test the live URL.
- **Security:** GitHub OIDC federation with a least-privilege IAM role that only the `main` branch of this repository can assume. ECR scan on push. No secrets in the repo.
- **Infrastructure as code:** Terraform for ECR, Lambda, the function URL, CloudWatch logs and the deploy role, with offline `terraform test` checks.
- **Cost control:** serverless hosting that stays in the AWS free tier for light traffic, ECR lifecycle rules and short log retention.

## Architecture

```mermaid
flowchart LR
    dev([Developer]) -->|git push| gh[GitHub repository]

    subgraph actions [GitHub Actions]
        ci[CI: lint, tests,<br/>image build, smoke test]
        cd[Deploy job]
    end

    gh --> ci --> cd
    cd -->|OIDC token| sts[AWS STS]
    sts -->|short-lived credentials<br/>for the deploy role| cd

    subgraph aws [AWS account]
        ecr[(Amazon ECR<br/>immutable tags, scan on push)]
        lambda[AWS Lambda<br/>container image +<br/>Lambda Web Adapter]
        url[Function URL<br/>HTTPS]
        logs[(CloudWatch Logs<br/>7-day retention)]
    end

    cd -->|docker push| ecr
    cd -->|update-function-code| lambda
    ecr --> lambda
    user([Visitor]) -->|HTTPS| url --> lambda
    lambda --> logs
```

The [AWS Lambda Web Adapter](https://github.com/awslabs/aws-lambda-web-adapter) runs inside the image as a Lambda extension. It turns Lambda events into normal HTTP requests for gunicorn, so the app needs no Lambda-specific code.

## The API

| Endpoint   | Returns                                                   |
|------------|-----------------------------------------------------------|
| `/`        | service name, message, version, environment, host, time   |
| `/health`  | `{"status": "ok"}` (used by Docker, Lambda and Kubernetes)|
| `/version` | build version (the git commit) and uptime                 |

Settings come from environment variables: `APP_ENV`, `APP_VERSION`, `GREETING`, `LOG_LEVEL`, `PORT`, `WEB_CONCURRENCY`.

## Repository layout

```text
.
├── app/                    Flask app, gunicorn config, runtime requirements
├── tests/                  pytest unit tests
├── Dockerfile              build → app → lambda / runtime targets
├── docker-compose.yml      local run
├── infra/                  Terraform: ECR, Lambda, function URL, OIDC deploy role
│   └── tests/              offline terraform tests (mocked AWS provider)
├── scripts/
│   ├── bootstrap.sh        first deploy from your machine
│   └── teardown.sh         delete everything in AWS
├── .github/workflows/
│   ├── ci.yml              PR checks (also called by deploy.yml)
│   └── deploy.yml          main branch → ECR → Lambda
└── Makefile                shortcuts for all of the above
```

## Run it locally

You need Docker. Python 3.13 is only needed for running tests outside Docker.

```bash
docker compose up --build
# in another terminal
curl http://localhost:8080/
curl http://localhost:8080/health
```

Or with `make`:

```bash
make install   # virtualenv + dev dependencies
make lint test # ruff + pytest
make run smoke # build, run on :8080, call it
make stop
```

## Deploy to AWS

You need an AWS account, the AWS CLI v2 signed in (`aws sts get-caller-identity` should work), Terraform 1.10 or newer and Docker with Buildx.

1. **Set your values.**

   ```bash
   cp infra/terraform.tfvars.example infra/terraform.tfvars
   # edit github_repository = "Umairbhai07/aws-serverless-cicd-pipeline"
   ```

   If your AWS account already has the GitHub OIDC provider (for example from the [terraform-aws-infrastructure](https://github.com/Umairbhai07/terraform-aws-infrastructure) repo), set `create_github_oidc_provider = false`.

2. **Run the first deploy.** Lambda needs an image before the function can exist, so the script creates ECR, pushes a first image and then creates the rest.

   ```bash
   ./scripts/bootstrap.sh
   ```

   It prints the app URL and four values.

3. **Give GitHub Actions those values.** In the GitHub repository, open **Settings → Secrets and variables → Actions → Variables** and add `AWS_REGION`, `AWS_ROLE_ARN`, `ECR_REPOSITORY` and `LAMBDA_FUNCTION_NAME`. These are not secrets: the role can only be assumed by this repository's `main` branch. With the GitHub CLI:

   ```bash
   gh variable set AWS_REGION --body us-east-1
   gh variable set AWS_ROLE_ARN --body arn:aws:iam::123456789012:role/pulse-api-github-deploy
   gh variable set ECR_REPOSITORY --body pulse-api
   gh variable set LAMBDA_FUNCTION_NAME --body pulse-api
   ```

4. **Push to `main`.** The Deploy workflow runs CI, builds the Lambda image, pushes it as `<repo>:<commit>`, updates the function and calls the live `/version` endpoint. The job summary shows the URL.

Until step 3 is done, the deploy job is skipped and only CI runs, so the repository is safe to make public before you deploy anything.

## How the pipeline signs in to AWS

There are no access keys anywhere. The deploy job asks GitHub for an OIDC token (`permissions: id-token: write`) and trades it with AWS STS for one-hour credentials. The IAM role trusts that token only when:

- the audience is `sts.amazonaws.com`, and
- the subject is `repo:<owner>/<repo>:ref:refs/heads/main`.

The role can push to this one ECR repository and update this one Lambda function, and nothing else. See `infra/main.tf`.

## Checks you can run without an AWS account

```bash
make lint test                      # Python
docker build --target runtime .     # image
hadolint Dockerfile                 # Dockerfile lint
cd infra && terraform fmt -check && terraform init -backend=false && terraform validate && terraform test
```

`terraform test` uses a mocked AWS provider. It checks that the deploy role trusts only the `main` branch, that ECR tags are immutable and scanned, that an existing OIDC provider can be reused, and that a malformed repository name is rejected.

## Cost notes

Sized to stay in or near the AWS free tier. Prices are for us-east-1; check the [AWS Free Tier](https://aws.amazon.com/free/) page for the terms on your account, since accounts created after mid-2025 get a credit-based free plan.

| Resource            | What it costs for light traffic                                                   |
|---------------------|-----------------------------------------------------------------------------------|
| Lambda              | 1M requests and 400,000 GB-seconds a month are free. Light traffic stays well below. |
| Function URL        | No extra charge beyond Lambda.                                                    |
| ECR storage         | About $0.10 per GB-month. The lifecycle rule keeps 5 images (well under 1 GB).    |
| CloudWatch Logs     | 5 GB of ingestion a month is free; logs are kept for 7 days.                      |
| Data out            | 100 GB a month to the internet is free.                                           |
| GitHub Actions      | Free for public repositories.                                                     |

Expect roughly **$0 to $0.10 a month**. The function URL is public, so as a guard against unexpected traffic you can set `reserved_concurrency` (for example `5`) once your account's Lambda concurrency quota allows it, and add an AWS Budgets alert (the [terraform-aws-infrastructure](https://github.com/Umairbhai07/terraform-aws-infrastructure) repo has a module for this).

## Teardown

```bash
./scripts/teardown.sh
```

This runs `terraform destroy`, which removes the function, function URL, log group, IAM roles, the OIDC provider (if this repo created it) and the ECR repository with its images. Remove the GitHub repository variables too if you won't deploy again.

## Roadmap

- Add a staging environment with a second role trusted for a `staging` branch or a GitHub environment.
- Swap Lambda for ECS Fargate behind an Application Load Balancer (more typical for long-running services, but about $25+ a month).
- Sign images with cosign and verify them before deploy.
- Pin GitHub Actions to commit SHAs; Dependabot (`.github/dependabot.yml`) already keeps versions current.

## Author

Built and maintained by [@Umairbhai07](https://github.com/Umairbhai07).

## License

MIT, see [LICENSE](LICENSE).
