# Enrich output with information in order to facilitate automatic policy remediation
#     by downstream unit
#    - subscriptions found in ALZ management groups
#    - policy assignments with parameters thumbprints for each subscription
#    - assignment details with policyReferences and definitions in case of policySet

data "azapi_resource_action" "subscriptions_in_alz_scope" {
  type        = "Microsoft.ResourceGraph@2024-04-01"
  resource_id = "/providers/Microsoft.ResourceGraph"

  method = "POST"
  action = "resources"

  body = {
    query = <<-QUERY
resourcecontainers
  | where type =~ 'microsoft.resources/subscriptions'
  | where properties.state =~ 'Enabled'
  | extend chain = properties.managementGroupAncestorsChain
  | mv-expand with_itemindex = rootLevel ancestor = chain
  | where tostring(ancestor.name) =~ '${local.alz_parent_management_group_resource_name}'
  | extend state = tostring(properties.state)
  | mv-expand with_itemindex = level managementGroup = chain
  | where level <= rootLevel
  | summarize managementGroups = make_list(tostring(managementGroup.name)) by id, subscriptionId, name, state
QUERY
    managementGroups = [
      local.alz_parent_management_group_resource_name
    ]
    options = {
      resultFormat = "objectArray"
      "$top"       = 1000
    }
  }

  response_export_values = [
    "*"
  ]

  depends_on = [
    module.alz
  ]
}

data "azapi_resource" "policy_assignments" {
  for_each = module.alz.policy_assignment_resource_ids

  resource_id = each.value
  type        = "Microsoft.Authorization/policyAssignments@2026-07-01"

  response_export_values = {
    id                 = "id"
    name               = "name"
    displayName        = "properties.displayName",
    enforcementMode    = "properties.enforcementMode"
    policyDefinitionId = "properties.policyDefinitionId",
    scope              = "properties.scope",
    parameters         = "properties.parameters"
    type               = "type"
  }

  depends_on = [
    module.alz
  ]
}

# get details from policy and policySets referenced by the assignments
data "azapi_resource" "policy_definitions" {
  for_each = module.alz.policy_assignment_resource_ids

  resource_id = data.azapi_resource.policy_assignments[each.key].output.policyDefinitionId
  # type could be either policySetDefinitions or policyDefinitions depending on the resource ID
  type = "${regexall("(?i)/providers/(Microsoft[.]Authorization/[^/]+)", data.azapi_resource.policy_assignments[each.key].output.policyDefinitionId)[0][0]}@2026-07-01"

  response_export_values = {
    id                = "id"
    name              = "name"
    displayName       = "properties.displayName"
    policyDefinitions = "properties.policyDefinitions[*].{definitionVersion: definitionVersion, policyDefinitionId: policyDefinitionId, policyDefinitionReferenceId: policyDefinitionReferenceId}"
    policyType        = "properties.policyType"
    version           = "properties.version"
  }
  # response_export_values = ["*"]

  depends_on = [
    module.alz
  ]
}

locals {
  alz_policy_assignments_with_thumbprints = {
    for key, assignment in data.azapi_resource.policy_assignments :
    key => {
      id                           = assignment.output.id
      name                         = assignment.output.name
      scope                        = assignment.output.scope
      policyDefinitionId           = assignment.output.policyDefinitionId
      policyDefinitionReferenceIds = try(data.azapi_resource.policy_definitions[key].output.policyDefinitions[*].policyDefinitionReferenceId, [])
      # thumbprints serve as simple trigger for re-evaluation of policy state
      #     and replacement of policyRemediation by downstream module
      parametersThumbprint = sha256(jsonencode(assignment.output.parameters))
      policyDefinitionThumbprint = sha256(jsonencode({
        version           = data.azapi_resource.policy_definitions[key].output.version
        policyType        = data.azapi_resource.policy_definitions[key].output.policyType
        policyDefinitions = data.azapi_resource.policy_definitions[key].output.policyDefinitions
      }))
    }
  }

  alz_subscription_policy_assignments = {
    for k, v in data.azapi_resource_action.subscriptions_in_alz_scope.output.data : v.id => {
      id               = v.id
      subscriptionId   = v.subscriptionId
      managementGroups = v.managementGroups
      policyAssignmentsThumbprint = sha256(jsonencode({
        for pak, pav in local.alz_policy_assignments_with_thumbprints : pak => {
          id                         = pav.id
          name                       = pav.name
          parametersThumbprint       = pav.parametersThumbprint
          policyDefinitionThumbprint = pav.policyDefinitionThumbprint
          policyDefinitionId         = pav.policyDefinitionId
        }
        if contains(v.managementGroups, split("/", pak)[0])
      }))
    }
  }
}
