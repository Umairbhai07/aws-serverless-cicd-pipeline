variable "aws_region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name used for the ECR repository, Lambda function and IAM role."
  type        = string
  default     = "pulse-api"

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{2,40}$", var.project_name))
    error_message = "Use 3-41 lowercase letters, digits or hyphens."
  }
}

variable "github_repository" {
  description = "GitHub repository allowed to deploy, as owner/name (for example your-user/aws-serverless-cicd-pipeline)."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "Use the form owner/name."
  }
}

variable "github_branch" {
  description = "Only workflows running on this branch can assume the deploy role."
  type        = string
  default     = "main"
}

variable "create_github_oidc_provider" {
  description = "Create the GitHub OIDC identity provider. An AWS account can hold only one; set to false if it already exists (for example from the terraform-aws-infrastructure repo)."
  type        = bool
  default     = true
}

variable "image_tag" {
  description = "Image tag used when Terraform creates the function. Later deploys come from GitHub Actions, and Terraform ignores the image after that."
  type        = string
  default     = "bootstrap"
}

variable "lambda_memory_mb" {
  description = "Memory for the function, in MB. 512 MB keeps cold starts reasonable and stays inside the free tier for light traffic."
  type        = number
  default     = 512
}

variable "lambda_timeout_seconds" {
  description = "Function timeout, in seconds."
  type        = number
  default     = 15
}

variable "reserved_concurrency" {
  description = "Cap on concurrent executions, a simple guard against surprise bills. -1 means no cap. New accounts with a low concurrency quota must leave this at -1."
  type        = number
  default     = -1
}

variable "log_retention_days" {
  description = "How long to keep CloudWatch logs."
  type        = number
  default     = 7
}

variable "images_to_keep" {
  description = "Number of images ECR keeps; older ones are deleted to keep storage near zero."
  type        = number
  default     = 5
}
