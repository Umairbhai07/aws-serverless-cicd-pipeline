#!/usr/bin/env bash
# Deletes everything this repo created in AWS (ECR images included).
set -euo pipefail
cd "$(dirname "$0")/../infra"
terraform destroy -input=false
