variable "cluster_roles" {
  description = "Map of cluster role name to rules"
  type = map(object({
    labels      = optional(map(string), {})
    annotations = optional(map(string), {})
    rules = list(object({
      api_groups = list(string)
      resources  = list(string)
      verbs      = list(string)
    }))
  }))
  default = {}

  validation {
    condition = alltrue([
      for role_name, role_config in var.cluster_roles : length(role_config.rules) > 0
    ])
    error_message = "Each Kubernetes ClusterRole must have at least one rule block. Empty rules are invalid per Kubernetes RBAC spec."
  }
}

variable "cluster_role_bindings" {
  description = "Map of cluster role binding name to configuration"
  type = map(object({
    labels      = optional(map(string), {})
    annotations = optional(map(string), {})
    role_ref    = string
    subjects = list(object({
      kind      = string
      name      = string
      api_group = optional(string, "rbac.authorization.k8s.io")
    }))
  }))
  default = {}
}

variable "roles" {
  description = "Map of role name to namespace-scoped rules. Key format is free; namespace field targets the namespace."
  type = map(object({
    namespace   = string
    labels      = optional(map(string), {})
    annotations = optional(map(string), {})
    rules = list(object({
      api_groups = list(string)
      resources  = list(string)
      verbs      = list(string)
    }))
  }))
  default = {}

  validation {
    condition = alltrue([
      for role_name, role_config in var.roles : length(role_config.rules) > 0
    ])
    error_message = "Each Kubernetes Role must have at least one rule block. Empty rules are invalid per Kubernetes RBAC spec."
  }
}

variable "role_bindings" {
  description = "Map of role binding name to namespace-scoped configuration"
  type = map(object({
    namespace   = string
    role_ref    = string
    labels      = optional(map(string), {})
    annotations = optional(map(string), {})
    subjects = list(object({
      kind      = string
      name      = string
      api_group = optional(string, "rbac.authorization.k8s.io")
    }))
  }))
  default = {}
}

variable "role_name" {
  description = "Actual metadata.name for namespace-scoped roles (map keys are unique-per-namespace composites)."
  type        = string
  default     = ""
}

variable "role_binding_name" {
  description = "Actual metadata.name for namespace-scoped role bindings."
  type        = string
  default     = ""
}
