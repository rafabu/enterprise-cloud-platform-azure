variable "policy_assignments_with_thumbprints" {
  type = map(object({
    id                 = string
    name               = string
    scope              = string
    policyDefinitionId = string
    # reference IDs in case of policy set
    policyDefinitionReferenceIds = optional(list(string), [])
    parametersThumbprint         = optional(string, "")
    policyDefinitionThumbprint   = optional(string, "")
  }))
  description = "objects used to remediate policies (typically at management group scope)"
}

variable "subscription_policy_assignments_with_thumbprint" {
  type = map(object({
    id                          = string
    subscriptionId              = string
    policyAssignmentsThumbprint = optional(string, "")
  }))
  description = "objects used to trigger policyState evaluations at subscription level"
}
