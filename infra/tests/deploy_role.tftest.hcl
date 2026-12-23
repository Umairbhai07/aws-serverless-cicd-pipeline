# Offline tests: a mocked AWS provider, so no account or credentials are needed.
# Run with `terraform test` inside infra/. "apply" here only applies to the mocks.

mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  # Real-looking ARNs, because the provider validates them.
  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::123456789012:role/mock"
    }
  }

  mock_resource "aws_iam_openid_connect_provider" {
    defaults = {
      arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    }
  }

  mock_resource "aws_ecr_repository" {
    defaults = {
      arn            = "arn:aws:ecr:us-east-1:123456789012:repository/pulse-api"
      repository_url = "123456789012.dkr.ecr.us-east-1.amazonaws.com/pulse-api"
    }
  }

  mock_resource "aws_lambda_function" {
    defaults = {
      arn = "arn:aws:lambda:us-east-1:123456789012:function:pulse-api"
    }
  }
}

variables {
  github_repository = "example-user/aws-serverless-cicd-pipeline"
}

run "deploy_role_trusts_only_main_branch_of_the_repo" {
  command = apply # mocked provider: nothing is created

  assert {
    condition = (
      jsondecode(aws_iam_role.github_deploy.assume_role_policy).Statement[0].Condition.StringEquals["token.actions.githubusercontent.com:sub"]
      == "repo:example-user/aws-serverless-cicd-pipeline:ref:refs/heads/main"
    )
    error_message = "The deploy role must trust only the main branch of the configured repository."
  }
}

run "ecr_tags_are_immutable_and_scanned" {
  command = apply # mocked provider: nothing is created

  assert {
    condition     = aws_ecr_repository.app.image_tag_mutability == "IMMUTABLE"
    error_message = "Image tags should be immutable."
  }

  assert {
    condition     = aws_ecr_repository.app.image_scanning_configuration[0].scan_on_push
    error_message = "Images should be scanned on push."
  }
}

run "existing_oidc_provider_can_be_reused" {
  command = apply # mocked provider: nothing is created

  variables {
    create_github_oidc_provider = false
  }

  override_data {
    target = data.aws_iam_openid_connect_provider.github[0]
    values = {
      arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com"
    }
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0
    error_message = "No new OIDC provider should be created when reusing an existing one."
  }
}

run "bad_repository_name_is_rejected" {
  command = plan

  variables {
    github_repository = "not-a-repo"
  }

  expect_failures = [var.github_repository]
}
