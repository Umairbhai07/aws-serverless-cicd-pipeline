output "function_url" {
  description = "Public HTTPS endpoint of the app."
  value       = aws_lambda_function_url.app.function_url
}

output "ecr_repository_url" {
  description = "Push images here."
  value       = aws_ecr_repository.app.repository_url
}

output "github_actions_variables" {
  description = "Values to save as GitHub repository variables (Settings > Secrets and variables > Actions > Variables)."
  value = {
    AWS_REGION           = var.aws_region
    AWS_ROLE_ARN         = aws_iam_role.github_deploy.arn
    ECR_REPOSITORY       = aws_ecr_repository.app.name
    LAMBDA_FUNCTION_NAME = aws_lambda_function.app.function_name
  }
}
