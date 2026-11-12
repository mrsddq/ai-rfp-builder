variable "releases" {
  description = "Map of release name to Helm chart configuration"
  type = map(object({
    chart            = string
    repository       = string
    version          = string
    namespace        = string
    values           = optional(list(string), [])
    set              = optional(map(string), {})
    create_namespace = optional(bool, false)
    wait             = optional(bool, true)
    timeout          = optional(number, 300)
  }))
}
