variable "storage_classes" {
  description = "Map of storage class name to configuration"
  type = map(object({
    provisioner            = string
    parameters             = optional(map(string), {})
    reclaim_policy         = optional(string, "Retain")
    volume_binding_mode    = optional(string, "WaitForFirstConsumer")
    is_default             = optional(bool, false)
    allow_volume_expansion = optional(bool, true)
    mount_options          = optional(list(string), [])
    labels                 = optional(map(string), {})
    annotations            = optional(map(string), {})
  }))
}
