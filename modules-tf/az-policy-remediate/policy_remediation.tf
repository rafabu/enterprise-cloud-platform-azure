# ------------------------ REMEDIATION -----------------------------
data "azapi_resource" "policy_assignments" {
  for_each = local.assignments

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

# Only read when remediation_filters use scopes. Filtering getEntities by name returns the entity
# and all its descendant management groups and subscriptions, each with its parent chain.
data "azapi_resource_action" "scope_hierarchy" {
  for_each = local.scope_filtering ? toset([
    for assignment in local.assignments : lower(regex(local.entity_name_pattern, assignment.scope)[0])
  ]) : toset([])

  type        = "Microsoft.Management@2023-04-01"
  resource_id = "/providers/Microsoft.Management"
  action      = "getEntities"
  query_parameters = {
    "$filter" = ["name eq '${each.key}'"]
  }
  response_export_values = {
    entities = "value[].{id: id, chain: properties.parentNameChain || `[]`}"
    nextLink = "nextLink"
  }

  # getEntities pages are not followed; a partial hierarchy would silently mis-target
  #     scope includes/excludes, so refuse to plan instead.
  lifecycle {
    postcondition {
      condition     = self.output.nextLink == null
      error_message = "The management group hierarchy below '${each.key}' was returned in multiple pages, which remediation_filters scopes cannot evaluate safely. Narrow the scopes or use assignment-level filters only."
    }
  }
}

# Resource groups of subscriptions in which a resource group is excluded (the siblings get remediated).
data "azapi_resource_list" "resource_groups" {
  for_each = toset([
    for scope in local.filter_scopes.exclude : regex(local.resource_group_pattern, scope)[0]
    if can(regex(local.resource_group_pattern, scope))
  ])

  type      = "Microsoft.Resources/resourceGroups@2022-09-01"
  parent_id = "/subscriptions/${each.key}"
  response_export_values = {
    ids = "value[].id"
  }
}

check "remediation_filter_scopes" {
  assert {
    condition = alltrue([
      for scope in distinct(concat(local.filter_scopes.include, local.filter_scopes.exclude)) :
      contains(flatten(values(local.ancestry)), scope)
    ])
    error_message = "Some remediation_filters scopes are not related to any filtered assignment scope (or are not visible) and are ignored: ${join(", ", [for scope in distinct(concat(local.filter_scopes.include, local.filter_scopes.exclude)) : scope if !contains(flatten(values(local.ancestry)), scope)])}"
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
# var.remediation_filters narrow candidates and where they are remediated. Every filter is turned into
# scopes: an include rule without scopes means "the assignment scope", an exclude rule without scopes
# excludes the assignment scope. A candidate is then remediated at:
#   - its included scopes that are at or below the assignment scope (an included ancestor = assignment scope),
#   - minus excluded scopes: an included scope at or below an excluded one is dropped; an included scope
#     containing an excluded one is replaced by its children that are not (and do not contain) excluded scopes.
# Remediation key: candidate key when remediating at the assignment scope, else "<candidate key>@<scope>".
#
# Locals:
#   assignment_rules    filter rules whose 'assignment' matches, per assignment
#   assignments         input assignments not ruled out by assignment-level filters (limits API reads)
#   initiative_keys     assignments that target a policySet
#   assignment_values   assignment parameter values      (lowercase name => tostring(value))
#   initiative_defaults policySet parameter defaults     (lowercase name => tostring(default))
#   initiative_members  policySet members                (assignment => referenceId => member)
#   candidates          input objects plus the definition to evaluate and the values bound to it
#   candidate_scopes    include / exclude scopes per candidate (lowercase IDs; empty include = not selected)
#   definition_ids      exact (version-pinned) policy definition ID per selected candidate
#   definition_effects  step 2 result per candidate
#   effects             final effect per candidate (steps 1-3)
#   filter_scopes       all scopes used in include / exclude rules
#   ancestry            scope ID => [root, ..., parent, scope] for MGs, subscriptions and resource groups
#                       found below the assignment scopes; "x is at or below y" = contains(ancestry[x], y)
#   remediation_roots   included scopes, clipped to the assignment scope
#   remediation_targets final remediation scopes per candidate (excluded scopes cut out)
#   remediations        remediation per DeployIfNotExists candidate and target scope
#
# Parameter names are lowercased because Azure compares them case-insensitively (AMBA mixes e.g.
#   "LBDataPath..." and "LBDatapath..."). Values are converted with tostring(); values that
#   cannot be converted (objects, lists) are dropped. Effects are always strings, and a uniform
#   map(string) avoids Terraform type-unification errors across AMBA's mixed parameter types.
locals {
  version_pattern          = "^[0-9]+\\.[0-9]+\\.[0-9]+(?:-preview)?$"
  effect_parameter_pattern = "(?i)^\\s*\\[\\s*parameters\\(\\s*'([^']+)'\\s*\\)\\s*\\]\\s*$"
  entity_name_pattern      = "(?i)^/(?:providers/microsoft\\.management/managementgroups|subscriptions)/([^/]+)"
  resource_group_pattern   = "(?i)^/subscriptions/([^/]+)/resourcegroups/[^/]+$"

  assignment_rules = {
    for key, assignment in var.policy_assignments_with_thumbprints : key => {
      for kind, rules in var.remediation_filters : kind => [
        for rule in rules : rule
        if rule.assignment == null || contains([lower(key), lower(assignment.name), lower(assignment.id)], lower(trimspace(coalesce(rule.assignment, "-"))))
      ]
    }
  }

  assignments = {
    for key, assignment in var.policy_assignments_with_thumbprints : key => assignment
    if(length(var.remediation_filters.include) == 0 || length(local.assignment_rules[key].include) > 0) && !anytrue([
      for rule in local.assignment_rules[key].exclude : rule.policy_definition_reference_ids == null && rule.scopes == null
    ])
  }

  initiative_keys = toset([
    for key, assignment in local.assignments : key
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
      for key, assignment in local.assignments : key => merge(assignment, {
        policyDefinitionReferenceId = null
        assignmentKey               = key
        assignmentScope             = lower(assignment.scope)
        definitionId                = assignment.policyDefinitionId
        definitionVersion           = data.azapi_resource.policy_assignments[key].output.version
        boundValues                 = local.assignment_values[key]
      }) if !contains(local.initiative_keys, key)
    },
    [
      for key, assignment in local.assignments : {
        for ref in assignment.policyDefinitionReferenceIds : "${key}/${ref}" => merge(assignment, {
          policyDefinitionReferenceId = ref
          assignmentKey               = key
          assignmentScope             = lower(assignment.scope)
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

  candidate_scopes = {
    for key, candidate in local.candidates : key => {
      for kind, rules in local.assignment_rules[candidate.assignmentKey] : kind => (
        kind == "include" && length(var.remediation_filters.include) == 0 ? [candidate.assignmentScope] : distinct([
          for scope in flatten([
            for rule in rules : coalesce(rule.scopes, [candidate.scope])
            if rule.policy_definition_reference_ids == null || contains(
              [for id in coalesce(rule.policy_definition_reference_ids, []) : lower(id)],
              lower(coalesce(candidate.policyDefinitionReferenceId, "-"))
            )
          ]) : lower(scope)
        ])
      )
    }
  }

  definition_ids = {
    for key, candidate in local.candidates : key => (
      candidate.definitionVersion == null ? candidate.definitionId :
      "${candidate.definitionId}/versions/${regex(local.version_pattern, candidate.definitionVersion)}"
    ) if length(local.candidate_scopes[key].include) > 0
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
    for key, id in local.definition_ids : key => lower(concat(
      [
        for override in data.azapi_resource.policy_assignments[local.candidates[key].assignmentKey].output.overrides : override.value
        if local.candidates[key].policyDefinitionReferenceId == null ? length(override.selectors) == 0 : alltrue([
          for selector in override.selectors :
          (try(selector.in, null) == null ? true : contains(selector.in, local.candidates[key].policyDefinitionReferenceId)) &&
          (try(selector.notIn, null) == null ? true : !contains(selector.notIn, local.candidates[key].policyDefinitionReferenceId))
        ])
      ],
      [
        can(regex(local.effect_parameter_pattern, local.definition_effects[key])) ? try(
          local.assignment_values[local.candidates[key].assignmentKey][lower(regex(local.effect_parameter_pattern, local.definition_effects[key])[0])],
          local.initiative_defaults[local.candidates[key].assignmentKey][lower(regex(local.effect_parameter_pattern, local.definition_effects[key])[0])]
        ) : local.definition_effects[key]
      ]
    )[0])
  }

  filter_scopes = {
    for kind, rules in var.remediation_filters : kind => distinct([
      for scope in flatten([for rule in rules : coalesce(rule.scopes, [])]) : lower(scope)
    ])
  }
  scope_filtering = length(flatten(values(local.filter_scopes))) > 0

  entity_ancestry = merge([
    for lookup in data.azapi_resource_action.scope_hierarchy : {
      for entity in lookup.output.entities : lower(entity.id) => concat(
        [for name in entity.chain : "/providers/microsoft.management/managementgroups/${lower(name)}"],
        [lower(entity.id)]
      )
    }
  ]...)

  ancestry = merge(local.entity_ancestry, {
    for rg in distinct(concat(
      [
        for scope in concat(local.filter_scopes.include, local.filter_scopes.exclude, [for assignment in local.assignments : lower(assignment.scope)]) :
        scope if can(regex(local.resource_group_pattern, scope))
      ],
      [for id in flatten([for list in data.azapi_resource_list.resource_groups : list.output.ids]) : lower(id)]
    )) : rg => concat(local.entity_ancestry["/subscriptions/${lower(regex(local.resource_group_pattern, rg)[0])}"], [rg])
    if contains(keys(local.entity_ancestry), "/subscriptions/${lower(regex(local.resource_group_pattern, rg)[0])}")
  })

  remediation_roots = {
    for key, effect in local.effects : key => distinct([
      for scope in local.candidate_scopes[key].include :
      contains(try(local.ancestry[local.candidates[key].assignmentScope], [local.candidates[key].assignmentScope]), scope) ? local.candidates[key].assignmentScope : scope
      if contains(try(local.ancestry[local.candidates[key].assignmentScope], [local.candidates[key].assignmentScope]), scope) || contains(try(local.ancestry[scope], [scope]), local.candidates[key].assignmentScope)
    ]) if effect == "deployifnotexists"
  }

  remediation_targets = {
    for key, roots in local.remediation_roots : key => distinct(flatten([
      for root in roots : anytrue(concat(
        [for other in roots : other != root && contains(try(local.ancestry[root], [root]), other)],
        [for excluded in local.candidate_scopes[key].exclude : contains(try(local.ancestry[root], [root]), excluded)]
        )) ? [] : [
        for scope, chain in merge({ (root) = [root] }, local.ancestry) : scope
        if contains(chain, root) && !anytrue([
          # scope is at/below an excluded scope or contains one
          for excluded in local.candidate_scopes[key].exclude :
          contains(chain, excluded) || contains(try(local.ancestry[excluded], [excluded]), scope)
          ]) && (scope == root || anytrue([
            # parent contains an excluded scope, so its remaining children are remediated individually
            for excluded in local.candidate_scopes[key].exclude :
            contains(try(local.ancestry[excluded], [excluded]), try(chain[length(chain) - 2], ""))
        ]))
      ]
    ]))
  }

  remediations = merge([
    for key, targets in local.remediation_targets : {
      for target in targets : (target == local.candidates[key].assignmentScope ? key : "${key}@${target}") => merge(local.candidates[key], {
        remediationScope = target == local.candidates[key].assignmentScope ? local.candidates[key].scope : target
      })
    }
  ]...)
}

resource "terraform_data" "policy_remediation" {
  for_each = local.remediations

  input = {
    id                          = each.value.id
    scope                       = each.value.remediationScope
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
