variable "config" {
  type        = map(string)
  description = "Project configuration: { entity, project, env, region, service, svc_suffix, name_prefix, global }. Required: entity, project, env. service is always required; svc_suffix is optional override."
}

variable "randomise" {
  default     = false
  description = "add random characters to the name"
}

variable "cloud" {
  default     = "aws"
  description = "public cloud type: default 'aws'. acceptable values: aws, gcp, azure."

  validation {
    condition     = can(regex("^(aws|gcp|azure)$", var.cloud))
    error_message = "Error: Valid values for Env are: aws, gcp, azure."
  }
}

variable "extra_tags" {
  type        = map(string)
  description = "Addtional Default tags"
  default     = {}
}
