#!/usr/bin/env bash
# First-time deploy from your own machine.
#
# Lambda needs an image to exist before the function can be created, so this:
#   1. creates the ECR repository,
#   2. builds and pushes a first image tagged "bootstrap",
#   3. creates everything else (Lambda, function URL, GitHub OIDC role).
# After this, every push to main deploys through GitHub Actions.
#
# Needs: terraform >= 1.10, docker, aws CLI v2 signed in to your account,
# and infra/terraform.tfvars (copy infra/terraform.tfvars.example).
set -euo pipefail

cd "$(dirname "$0")/../infra"

if [[ ! -f terraform.tfvars ]]; then
  echo "Missing infra/terraform.tfvars. Copy terraform.tfvars.example and edit it first." >&2
  exit 1
fi

terraform init -input=false
terraform apply -input=false \
  -target=aws_ecr_repository.app \
  -target=aws_ecr_lifecycle_policy.app

repo_url=$(terraform output -raw ecr_repository_url)
repo_name=${repo_url#*/}
region=$(terraform output -json github_actions_variables | python3 -c 'import json,sys; print(json.load(sys.stdin)["AWS_REGION"])')
registry=${repo_url%%/*}

if aws ecr describe-images --region "$region" --repository-name "$repo_name" \
     --image-ids imageTag=bootstrap >/dev/null 2>&1; then
  echo "Image ${repo_url}:bootstrap already exists, skipping build."
else
  aws ecr get-login-password --region "$region" | docker login --username AWS --password-stdin "$registry"
  # Lambda accepts single-platform images only, so provenance attestations are off.
  docker buildx build ../ \
    --target lambda \
    --platform linux/amd64 \
    --provenance=false \
    --build-arg APP_VERSION=bootstrap \
    --tag "${repo_url}:bootstrap" \
    --push
fi

terraform apply -input=false

echo
echo "Done. App URL:"
terraform output -raw function_url
echo
echo "Save these as GitHub repository variables:"
terraform output github_actions_variables
