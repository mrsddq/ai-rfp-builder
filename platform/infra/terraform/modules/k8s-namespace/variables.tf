variable "namespaces" {
  description = "Map of namespace name to configuration"
  type = map(object({
    labels      = optional(map(string), {})
    annotations = optional(map(string), {})
  }))
}
