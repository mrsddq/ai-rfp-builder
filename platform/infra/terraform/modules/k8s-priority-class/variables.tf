variable "priority_classes" {
  description = "Map of priority class name to configuration"
  type = map(object({
    value             = number
    global_default    = optional(bool, false)
    preemption_policy = optional(string, "PreemptLowerPriority")
    description       = optional(string, "")
    labels            = optional(map(string), {})
    annotations       = optional(map(string), {})
  }))
}
