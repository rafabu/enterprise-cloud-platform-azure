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
  description = "Policy and initiative assignments to consider for remediation (typically at management group scope). Only standalone policies and initiative reference IDs whose effective effect is DeployIfNotExists are remediated."
}

variable "subscription_policy_assignments_with_thumbprint" {
  type = map(object({
    id                          = string
    subscriptionId              = string
    policyAssignmentsThumbprint = optional(string, "")
  }))
  description = "objects used to trigger policyState evaluations at subscription level"
}

variable "remediation_filters" {
  type = object({
    include = optional(list(object({
      assignment                      = optional(string)
      policy_definition_reference_ids = optional(list(string))
      scopes                          = optional(list(string))
    })), [])
    exclude = optional(list(object({
      assignment                      = optional(string)
      policy_definition_reference_ids = optional(list(string))
      scopes                          = optional(list(string))
    })), [])
  })
  default     = {}
  nullable    = false
  description = <<-EOT
    Optional filters that narrow down what is remediated. No filters = remediate every DeployIfNotExists policy at its assignment scope.

    Each rule selects by up to three attributes; an omitted attribute matches everything:
      assignment                      assignment key ("<mg>/<name>"), name or resource ID (case-insensitive; a name matches it at every scope)
      policy_definition_reference_ids policySet member reference IDs (a rule with this set never matches a standalone policy assignment)
      scopes                          management group, subscription or resource group IDs where remediation runs

    include  If any include rule exists, only candidates matched by at least one include rule are remediated.
             'scopes' limits remediation to those scopes below (or at) the assignment scope; without 'scopes' the whole assignment scope is used.
    exclude  Matched candidates are not remediated in 'scopes'; without 'scopes' they are not remediated at all.
             Exclude wins over include. To cut a scope out, the remaining sibling management groups, subscriptions or resource groups
             are remediated individually. Note: cutting out a resource group skips subscription-level resources of that subscription.

    Example:
      {
        include = [{ assignment = "Deploy-MDFC-Config" }, { assignment = "Deploy-Private-DNS-Zones", scopes = ["/subscriptions/<id>"] }]
        exclude = [{ scopes = ["/providers/Microsoft.Management/managementGroups/mg-sandbox"] }]
      }
  EOT

  validation {
    condition = alltrue(flatten([
      for rules in values(var.remediation_filters) : [
        for rule in rules : [
          for scope in coalesce(rule.scopes, []) :
          can(regex("(?i)^(/providers/Microsoft\\.Management/managementGroups/[^/]+|/subscriptions/[^/]+(/resourceGroups/[^/]+)?)$", scope))
        ]
      ]
    ]))
    error_message = "remediation_filters scopes must be management group, subscription or resource group resource IDs."
  }

  validation {
    condition = alltrue(flatten([
      for rules in values(var.remediation_filters) : [
        for rule in rules : [
          rule.assignment == null ? true : length(trimspace(rule.assignment)) > 0,
          rule.policy_definition_reference_ids == null ? true : length(rule.policy_definition_reference_ids) > 0,
          rule.scopes == null ? true : length(rule.scopes) > 0
        ]
      ]
    ]))
    error_message = "remediation_filters attributes must be omitted (= match all) or non-empty."
  }
}
