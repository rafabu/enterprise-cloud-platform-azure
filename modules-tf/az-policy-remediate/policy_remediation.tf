# ------------------------ REMEDIATION -----------------------------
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
    if contains(local.initiative_keys, key)
  }

  type = each.value.output.version == null ? "Microsoft.Authorization/policySetDefinitions@2026-07-01" : "Microsoft.Authorization/policySetDefinitions/versions@2026-07-01"
  resource_id = each.value.output.version == null ? var.policy_assignments_with_thumbprints[each.key].policyDefinitionId : (
    "${var.policy_assignments_with_thumbprints[each.key].policyDefinitionId}/versions/${regex(local.version_pattern, each.value.output.version)}"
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
  for_each = toset(values(local.definition_ids))

  type        = strcontains(lower(each.key), "/versions/") ? "Microsoft.Authorization/policyDefinitions/versions@2026-07-01" : "Microsoft.Authorization/policyDefinitions@2026-07-01"
  resource_id = each.key
  response_export_values = {
    effect     = "properties.policyRule.then.effect"
    parameters = "properties.parameters || `{}`"
  }
}

# Remediation is created per "candidate", only if its effective effect is DeployIfNotExists:
#   - policy assignment     -> one candidate, key "<assignment>", no policyDefinitionReferenceId
#   - policySet assignment  -> one candidate per member, key "<assignment>/<policyDefinitionReferenceId>"
#
# The effective effect is resolved like Azure does:
#   1. an assignment override (policyEffect) wins, if it applies to the candidate
#   2. otherwise the definition's policyRule effect; if it is "[parameters('x')]", x is taken from
#      the values bound to the definition (assignment parameters for a policy, member parameters
#      for a policySet member), falling back to the definition's default value
#   3. a policySet member's binding may again be "[parameters('y')]"; y is taken from the
#      assignment parameters, falling back to the policySet's default value
#
# Locals:
#   initiative_keys     assignments that target a policySet
#   assignment_values   assignment parameter values      (lowercase name => tostring(value))
#   initiative_defaults policySet parameter defaults     (lowercase name => tostring(default))
#   initiative_members  policySet members                (assignment => referenceId => member)
#   candidates          input objects plus the definition to evaluate and the values bound to it
#   definition_ids      exact (version-pinned) policy definition ID per candidate
#   definition_effects  step 2 result per candidate
#   effects             final effect per candidate (steps 1-3)
#
# Parameter names are lowercased because Azure compares them case-insensitively (AMBA mixes e.g.
#   "LBDataPath..." and "LBDatapath..."). Values are converted with tostring(); values that
#   cannot be converted (objects, lists) are dropped. Effects are always strings, and a uniform
#   map(string) avoids Terraform type-unification errors across AMBA's mixed parameter types.
locals {
  version_pattern          = "^[0-9]+\\.[0-9]+\\.[0-9]+(?:-preview)?$"
  effect_parameter_pattern = "(?i)^\\s*\\[\\s*parameters\\(\\s*'([^']+)'\\s*\\)\\s*\\]\\s*$"

  initiative_keys = toset([
    for key, assignment in var.policy_assignments_with_thumbprints : key
    if strcontains(lower(assignment.policyDefinitionId), "/providers/microsoft.authorization/policysetdefinitions/")
  ])

  assignment_values = {
    for key, assignment in data.azapi_resource.policy_assignments : key => {
      for name, parameter in assignment.output.parameters : lower(name) => tostring(parameter.value)
      if can(tostring(parameter.value))
    }
  }

  initiative_defaults = {
    for key, initiative in data.azapi_resource.initiatives : key => {
      for name, parameter in initiative.output.parameters : lower(name) => tostring(parameter.defaultValue)
      if can(tostring(parameter.defaultValue))
    }
  }

  initiative_members = {
    for key, initiative in data.azapi_resource.initiatives : key => {
      for member in initiative.output.references : member.policyDefinitionReferenceId => member
    }
  }

  candidates = merge(
    {
      for key, assignment in var.policy_assignments_with_thumbprints : key => merge(assignment, {
        policyDefinitionReferenceId = null
        assignmentKey               = key
        definitionId                = assignment.policyDefinitionId
        definitionVersion           = data.azapi_resource.policy_assignments[key].output.version
        boundValues                 = local.assignment_values[key]
      }) if !contains(local.initiative_keys, key)
    },
    [
      for key, assignment in var.policy_assignments_with_thumbprints : {
        for ref in assignment.policyDefinitionReferenceIds : "${key}/${ref}" => merge(assignment, {
          policyDefinitionReferenceId = ref
          assignmentKey               = key
          definitionId                = local.initiative_members[key][ref].policyDefinitionId
          definitionVersion = try(compact([
            try(local.initiative_members[key][ref].effectiveDefinitionVersion, ""),
            try(local.initiative_members[key][ref].definitionVersion, "")
          ])[0], null)
          boundValues = {
            for name, parameter in try(local.initiative_members[key][ref].parameters, {}) : lower(name) => tostring(parameter.value)
            if can(tostring(parameter.value))
          }
        })
      } if contains(local.initiative_keys, key)
    ]...
  )

  definition_ids = {
    for key, candidate in local.candidates : key => (
      candidate.definitionVersion == null ? candidate.definitionId :
      "${candidate.definitionId}/versions/${regex(local.version_pattern, candidate.definitionVersion)}"
    )
  }

  definition_effects = {
    for key, id in local.definition_ids : key => (
      can(regex(local.effect_parameter_pattern, data.azapi_resource.policy_definitions[id].output.effect)) ? try(
        local.candidates[key].boundValues[lower(regex(local.effect_parameter_pattern, data.azapi_resource.policy_definitions[id].output.effect)[0])],
        {
          for name, parameter in data.azapi_resource.policy_definitions[id].output.parameters : lower(name) => try(tostring(parameter.defaultValue), null)
        }[lower(regex(local.effect_parameter_pattern, data.azapi_resource.policy_definitions[id].output.effect)[0])]
      ) : data.azapi_resource.policy_definitions[id].output.effect
    )
  }

  effects = {
    for key, candidate in local.candidates : key => lower(concat(
      [
        for override in data.azapi_resource.policy_assignments[candidate.assignmentKey].output.overrides : override.value
        if candidate.policyDefinitionReferenceId == null ? length(override.selectors) == 0 : alltrue([
          for selector in override.selectors :
          (try(selector.in, null) == null ? true : contains(selector.in, candidate.policyDefinitionReferenceId)) &&
          (try(selector.notIn, null) == null ? true : !contains(selector.notIn, candidate.policyDefinitionReferenceId))
        ])
      ],
      [
        can(regex(local.effect_parameter_pattern, local.definition_effects[key])) ? try(
          local.assignment_values[candidate.assignmentKey][lower(regex(local.effect_parameter_pattern, local.definition_effects[key])[0])],
          local.initiative_defaults[candidate.assignmentKey][lower(regex(local.effect_parameter_pattern, local.definition_effects[key])[0])]
        ) : local.definition_effects[key]
      ]
    )[0])
  }
}

resource "terraform_data" "policy_remediation" {
  for_each = {
    for key, candidate in local.candidates : key => candidate
    if local.effects[key] == "deployifnotexists"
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
