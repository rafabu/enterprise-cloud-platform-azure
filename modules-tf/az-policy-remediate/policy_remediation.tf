# ------------------------ REMEDIATION -----------------------------
# Candidates are either members of an initiative assignment (one per policyDefinitionReferenceId)
#     or standalone policy assignments. Only those whose effective effect is DeployIfNotExists
#     are remediated.
data "azapi_resource" "policy_assignments" {
  for_each = var.policy_assignments_with_thumbprints

  type        = "Microsoft.Authorization/policyAssignments@2026-07-01"
  resource_id = each.value.id
  query_parameters = {
    "$expand" = ["EffectiveDefinitionVersion"]
  }
  response_export_values = {
    version    = "properties.effectiveDefinitionVersion || properties.definitionVersion"
    parameters = "properties.parameters || `{}`"
    overrides  = "properties.overrides[*].{kind: kind, value: value, selectors: selectors || `[]`} || `[]`"
  }

  lifecycle {
    postcondition {
      condition = alltrue([
        for override in self.output.overrides :
        lower(override.kind) == "policyeffect" && alltrue([
          for selector in override.selectors :
          lower(selector.kind) == "policydefinitionreferenceid"
        ])
      ])
      error_message = "Cannot determine a single effective policy effect for assignment ${each.value.id}: remediation supports only policy effect overrides without selectors or with policy definition reference ID selectors."
    }
  }
}

data "azapi_resource" "initiatives" {
  for_each = {
    for key, assignment in data.azapi_resource.policy_assignments : key => assignment
    if contains(local.initiative_assignment_keys, key)
  }

  type = each.value.output.version == null ? "Microsoft.Authorization/policySetDefinitions@2026-07-01" : "Microsoft.Authorization/policySetDefinitions/versions@2026-07-01"
  resource_id = each.value.output.version == null ? var.policy_assignments_with_thumbprints[each.key].policyDefinitionId : (
    "${var.policy_assignments_with_thumbprints[each.key].policyDefinitionId}/versions/${regex(local.exact_policy_version_pattern, each.value.output.version)}"
  )
  query_parameters = {
    "$expand" = ["EffectiveDefinitionVersion"]
  }
  response_export_values = {
    references = "properties.policyDefinitions"
    parameters = "properties.parameters || `{}`"
  }
}

data "azapi_resource" "policy_definitions" {
  for_each = toset(values(local.candidate_definition_ids))

  type        = strcontains(lower(each.key), "/versions/") ? "Microsoft.Authorization/policyDefinitions/versions@2026-07-01" : "Microsoft.Authorization/policyDefinitions@2026-07-01"
  resource_id = each.key
  response_export_values = {
    effect     = "properties.policyRule.then.effect"
    parameters = "properties.parameters || `{}`"
  }
}

locals {
  exact_policy_version_pattern = "^[0-9]+\\.[0-9]+\\.[0-9]+(?:-preview)?$"
  effect_parameter_pattern     = "(?i)^\\[\\s*parameters\\(\\s*'([^']+)'\\s*\\)\\s*\\]$"

  initiative_assignment_keys = toset([
    for key, assignment in var.policy_assignments_with_thumbprints : key
    if strcontains(lower(assignment.policyDefinitionId), "/providers/microsoft.authorization/policysetdefinitions/")
  ])

  # Azure treats parameter names case-insensitively; AMBA relies on that (e.g. LBDataPath vs LBDatapath).
  assignment_parameters = {
    for key, assignment in data.azapi_resource.policy_assignments : key => {
      for name, parameter in assignment.output.parameters : lower(name) => parameter
    }
  }

  initiative_parameters = {
    for key, initiative in data.azapi_resource.initiatives : key => {
      for name, parameter in initiative.output.parameters : lower(name) => parameter
    }
  }

  initiative_references = {
    for key, initiative in data.azapi_resource.initiatives : key => {
      for reference in initiative.output.references : reference.policyDefinitionReferenceId => reference
    }
  }

  initiative_member_candidate_list = [
    for k, v in var.policy_assignments_with_thumbprints : {
      for r in v.policyDefinitionReferenceIds : "${k}/${r}" => {
        id                          = v.id
        assignmentKey               = k
        scope                       = v.scope
        policyDefinitionId          = v.policyDefinitionId
        policyDefinitionReferenceId = r
        parametersThumbprint        = v.parametersThumbprint
        policyDefinitionThumbprint  = v.policyDefinitionThumbprint
      }
    } if contains(local.initiative_assignment_keys, k)
  ]

  remediation_candidates = merge(
    {
      for k, v in var.policy_assignments_with_thumbprints : k => {
        id                          = v.id
        assignmentKey               = k
        scope                       = v.scope
        policyDefinitionId          = v.policyDefinitionId
        policyDefinitionReferenceId = null
        parametersThumbprint        = v.parametersThumbprint
        policyDefinitionThumbprint  = v.policyDefinitionThumbprint
      } if !contains(local.initiative_assignment_keys, k)
    },
    zipmap(
      flatten([for entry in local.initiative_member_candidate_list : keys(entry)]),
      flatten([for entry in local.initiative_member_candidate_list : values(entry)])
    )
  )

  initiative_members = {
    for key, candidate in local.remediation_candidates :
    key => local.initiative_references[candidate.assignmentKey][candidate.policyDefinitionReferenceId]
    if candidate.policyDefinitionReferenceId != null
  }

  # pin the policy definition version actually in use by the initiative member respectively the assignment
  candidate_definition_versions = {
    for key, candidate in local.remediation_candidates : key => (
      candidate.policyDefinitionReferenceId != null ? coalesce(
        try(local.initiative_members[key].effectiveDefinitionVersion, null),
        try(local.initiative_members[key].definitionVersion, null),
        "none"
      ) : coalesce(data.azapi_resource.policy_assignments[candidate.assignmentKey].output.version, "none")
    )
  }

  candidate_definition_ids = {
    for key, candidate in local.remediation_candidates : key => (
      local.candidate_definition_versions[key] == "none" ?
      (candidate.policyDefinitionReferenceId != null ? local.initiative_members[key].policyDefinitionId : candidate.policyDefinitionId) :
      "${candidate.policyDefinitionReferenceId != null ? local.initiative_members[key].policyDefinitionId : candidate.policyDefinitionId}/versions/${regex(local.exact_policy_version_pattern, local.candidate_definition_versions[key])}"
    )
  }

  candidate_rules = {
    for key, id in local.candidate_definition_ids : key => data.azapi_resource.policy_definitions[id].output
  }

  candidate_effect_parameter_names = {
    for key, rule in local.candidate_rules : key => lower(regex(local.effect_parameter_pattern, trimspace(rule.effect))[0])
    if can(regex(local.effect_parameter_pattern, trimspace(rule.effect)))
  }

  # Value bound to the definition's effect parameter by the initiative member respectively the assignment.
  #     Only the (string) effect is extracted, as parameter objects differ in shape between sources.
  candidate_bound_effects = {
    for key, name in local.candidate_effect_parameter_names : key => (
      local.remediation_candidates[key].policyDefinitionReferenceId != null ?
      try(tostring({ for n, p in local.initiative_members[key].parameters : lower(n) => p }[name].value), null) :
      try(tostring(local.assignment_parameters[local.remediation_candidates[key].assignmentKey][name].value), null)
    )
  }

  candidate_definition_effects = {
    for key, rule in local.candidate_rules : key => (
      !contains(keys(local.candidate_effect_parameter_names), key) ? tostring(rule.effect) :
      local.candidate_bound_effects[key] != null ? local.candidate_bound_effects[key] :
      tostring({ for n, p in rule.parameters : lower(n) => p }[local.candidate_effect_parameter_names[key]].defaultValue)
    )
  }

  candidate_effect_overrides = {
    for key, candidate in local.remediation_candidates : key => [
      for override in data.azapi_resource.policy_assignments[candidate.assignmentKey].output.overrides : override.value
      if candidate.policyDefinitionReferenceId == null ? length(override.selectors) == 0 : alltrue([
        for selector in override.selectors :
        (try(selector.in, null) == null ? true : contains(selector.in, candidate.policyDefinitionReferenceId)) &&
        (try(selector.notIn, null) == null ? true : !contains(selector.notIn, candidate.policyDefinitionReferenceId))
      ])
    ]
  }

  # Resolve the assignment override first, then initiative parameter bindings of members.
  candidate_effects = {
    for key, candidate in local.remediation_candidates : key => (
      length(local.candidate_effect_overrides[key]) > 0 ? tostring(local.candidate_effect_overrides[key][0]) :
      candidate.policyDefinitionReferenceId != null && can(regex(local.effect_parameter_pattern, trimspace(local.candidate_definition_effects[key]))) ? tostring(try(
        local.assignment_parameters[candidate.assignmentKey][lower(regex(local.effect_parameter_pattern, trimspace(local.candidate_definition_effects[key]))[0])].value,
        local.initiative_parameters[candidate.assignmentKey][lower(regex(local.effect_parameter_pattern, trimspace(local.candidate_definition_effects[key]))[0])].defaultValue
      )) : local.candidate_definition_effects[key]
    )
  }
}

resource "terraform_data" "policy_remediation" {
  for_each = {
    for key, candidate in local.remediation_candidates : key => candidate
    if lower(local.candidate_effects[key]) == "deployifnotexists"
  }

  input = {
    id                          = each.value.id
    scope                       = each.value.scope
    policyDefinitionId          = each.value.policyDefinitionId
    policyDefinitionReferenceId = each.value.policyDefinitionReferenceId
  }

  triggers_replace = [
    each.value.id,
    each.value.scope,
    each.value.policyDefinitionId,
    each.value.parametersThumbprint,
    each.value.policyDefinitionThumbprint
  ]

  lifecycle {
    action_trigger {
      events = [
        after_create
      ]
      actions = [
        action.azapi_resource_action.policy_remediation
      ]
      on_failure = continue
    }

    destroy = false
  }

  depends_on = [
    terraform_data.subscription_policy_state_evaluation,
    time_sleep.post_evaluation_cool_down
  ]
}

# Policy remediation for a standalone policy assignment or an initiative member.
action "azapi_resource_action" "policy_remediation" {
  config {
    type = "Microsoft.PolicyInsights/remediations@2024-10-01"
    # construct a remediation task id freshly for every run by using a UUID
    resource_id = "${caller.output.scope}/providers/Microsoft.PolicyInsights/remediations/${uuid()}"

    method = "PUT"
    action = null # http request at resource

    body = {
      properties = {
        policyAssignmentId          = caller.output.id
        policyDefinitionReferenceId = try(caller.output.policyDefinitionReferenceId, null)
        failureThreshold = {
          percentage = 0 # 0 --> 0% are allowd to fail without notification
        }
        resourceDiscoveryMode = "ExistingNonCompliant" # "ReEvaluateCompliance": Evaluating compliance before remediation is only supported for remediations at subscription scope and below.
      }
    }
  }
}
