##################################################
#         AMBA Artefact Removal Actions          #
##################################################
#
#     This file does not implement any resources in its own right. It merely
#     adds "actions" which can be called to clean up resources created by
#     AMBA DINE policies. E.g. run them after destroying this module and the
#     Azure policies themselves.
#
#     Calling actions is done like
#      terraform apply -invoke="action.azapi_resource_action.amba_alert_delete"
#
#     Implemented Actions:
#      - action.azapi_resource_action.amba_policy_assignment_delete
#      - action.azapi_resource_action.amba_policy_set_definition_delete
#      - action.azapi_resource_action.amba_policy_definition_delete
#      - action.azapi_resource_action.amba_role_assignment_delete
#      - action.azapi_resource_action.amba_user_assigned_managed_identity_delete
#      - action.azapi_resource_action.amba_alert_delete
#      - action.azapi_resource_action.amba_alert_processing_rule_delete
#      - action.azapi_resource_action.amba_action_group_delete
#      - action.azapi_resource_action.amba_resource_group_delete
#
#     Functionality-wise this is based on AMBA's own `Start-AMBA-ALZ-Maintenance.ps1` script found in
#     https://github.com/Azure/azure-monitor-baseline-alerts
#

######      Microsoft.Insights/activityLogAlerts     #####
######      Microsoft.Insights/metricAlerts          ######
######      Microsoft.Insights/scheduledQueryRules   #####
data "azapi_resource_action" "deployed_amba_alerts_data" {
  type        = "Microsoft.ResourceGraph@2024-04-01"
  resource_id = "/providers/Microsoft.ResourceGraph"

  method = "POST"
  action = "resources"

  body = {
    query = <<-QUERY
resources
  | where type in~ ('Microsoft.Insights/metricAlerts','Microsoft.Insights/activityLogAlerts', 'Microsoft.Insights/scheduledQueryRules') and tags['${var.amba_deployed_by_amba_tag_name}'] =~ 'True'
  | project id
QUERY
    managementGroups = [
      var.amba_root_management_group_name
    ]
    options = {
      resultFormat = "objectArray"
      "$top"       = 1000
    }
  }

  response_export_values = [
    "*"
  ]
}

locals {
  alert_api_versions = {
    "microsoft.insights/activitylogalerts"   = "2026-01-01"
    "microsoft.insights/metricalerts"        = "2026-01-01"
    "microsoft.insights/scheduledqueryrules" = "2026-03-01"
  }

  alert_details = {
    for v in data.azapi_resource_action.deployed_amba_alerts_data.output.data : v.id => {
      resource_id = v.id
      type        = regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0]
      apiVersion  = local.alert_api_versions[lower(regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0])]
    }
  }
}

action "azapi_resource_action" "amba_alert_delete" {
  for_each = local.alert_details

  config {
    type        = "${each.value["type"]}@${each.value["apiVersion"]}"
    resource_id = each.value["resource_id"]

    method = "DELETE"
    action = null # http request at resource

    body = {}
  }
}


######      Microsoft.Authorization/policyAssignments     #####
data "azapi_resource_action" "deployed_amba_policy_assignment_data" {
  type        = "Microsoft.ResourceGraph@2024-04-01"
  resource_id = "/providers/Microsoft.ResourceGraph"

  method = "POST"
  action = "resources"

  body = {
    query = <<-QUERY
policyresources
  | where type =~ 'microsoft.authorization/policyAssignments'
  | extend metadata = parse_json(properties.metadata)
  | where metadata.${var.amba_deployed_by_amba_tag_name} =~ 'true'
  | project name, type, identity, id
QUERY
    managementGroups = [
      var.amba_root_management_group_name
    ]
    options = {
      resultFormat = "objectArray"
      "$top"       = 1000
    }
  }

  response_export_values = [
    "*"
  ]
}

locals {
  policy_assignment_api_versions = {
    "microsoft.authorization/policyassignments" = "2026-07-01"
  }

  policy_assignment_details = {
    for v in data.azapi_resource_action.deployed_amba_policy_assignment_data.output.data : v.id => {
      resource_id = v.id
      type        = regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0]
      apiVersion  = local.policy_assignment_api_versions[lower(regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0])]
    }
  }
}

action "azapi_resource_action" "amba_policy_assignment_delete" {
  for_each = local.policy_assignment_details

  config {
    type        = "${each.value["type"]}@${each.value["apiVersion"]}"
    resource_id = each.value["resource_id"]

    method = "DELETE"
    action = null # http request at resource

    body = {}
  }
}


######      Microsoft.Authorization/policySetDefinitions     #####
data "azapi_resource_action" "deployed_amba_policyset_definition_data" {
  type        = "Microsoft.ResourceGraph@2024-04-01"
  resource_id = "/providers/Microsoft.ResourceGraph"

  method = "POST"
  action = "resources"

  body = {
    query = <<-QUERY
policyresources
  | where type =~ 'microsoft.authorization/policysetdefinitions'
  | project name,metadata=parse_json(properties.metadata),type,id
  | where metadata.${var.amba_deployed_by_amba_tag_name} =~ 'true'
  | project id
QUERY
    managementGroups = [
      var.amba_root_management_group_name
    ]
    options = {
      resultFormat = "objectArray"
      "$top"       = 1000
    }
  }

  response_export_values = [
    "*"
  ]
}

locals {
  policy_set_definition_api_versions = {
    "microsoft.authorization/policysetdefinitions" = "2026-07-01"
  }

  policy_set_definition_details = {
    for v in data.azapi_resource_action.deployed_amba_policyset_definition_data.output.data : v.id => {
      resource_id = v.id
      type        = regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0]
      apiVersion  = local.policy_set_definition_api_versions[lower(regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0])]
    }
  }
}

action "azapi_resource_action" "amba_policy_set_definition_delete" {
  for_each = local.policy_set_definition_details

  config {
    type        = "${each.value["type"]}@${each.value["apiVersion"]}"
    resource_id = each.value["resource_id"]

    method = "DELETE"
    action = null # http request at resource

    body = {}
  }
}


######      Microsoft.Authorization/policyDefinitions     #####
data "azapi_resource_action" "deployed_amba_policy_definition_data" {
  type        = "Microsoft.ResourceGraph@2024-04-01"
  resource_id = "/providers/Microsoft.ResourceGraph"

  method = "POST"
  action = "resources"

  body = {
    query = <<-QUERY
policyresources
  | where type =~ 'microsoft.authorization/policyDefinitions'
  | project name,metadata=parse_json(properties.metadata),type,id
  | where metadata.${var.amba_deployed_by_amba_tag_name} =~ 'true'
  | project id
QUERY
    managementGroups = [
      var.amba_root_management_group_name
    ]
    options = {
      resultFormat = "objectArray"
      "$top"       = 1000
    }
  }

  response_export_values = [
    "*"
  ]
}

locals {
  policy_definition_api_versions = {
    "microsoft.authorization/policydefinitions" = "2026-07-01"
  }

  policy_definition_details = {
    for v in data.azapi_resource_action.deployed_amba_policy_definition_data.output.data : v.id => {
      resource_id = v.id
      type        = regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0]
      apiVersion  = local.policy_definition_api_versions[lower(regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0])]
    }
  }
}

action "azapi_resource_action" "amba_policy_definition_delete" {
  for_each = local.policy_definition_details

  config {
    type        = "${each.value["type"]}@${each.value["apiVersion"]}"
    resource_id = each.value["resource_id"]

    method = "DELETE"
    action = null # http request at resource

    body = {}
  }
}


######      Microsoft.Authorization/roleAssignments     #####
data "azapi_resource_action" "deployed_amba_role_assignment_data" {
  type        = "Microsoft.ResourceGraph@2024-04-01"
  resource_id = "/providers/Microsoft.ResourceGraph"

  method = "POST"
  action = "resources"

  body = {
    query = <<-QUERY
authorizationresources
  | where type =~ 'microsoft.authorization/roleassignments' and properties.description == '${var.amba_deployed_by_amba_tag_name}'
  | extend roleDefinitionId = tostring(split(properties.roleDefinitionId,'/')[4]), objectId = properties.principalId, scope = properties.scope
  | project id, roleDefinitionId, objectId, scope
QUERY
    managementGroups = [
      var.amba_root_management_group_name
    ]
    options = {
      resultFormat = "objectArray"
      "$top"       = 1000
    }
  }

  response_export_values = [
    "*"
  ]
}

locals {
  role_assignment_api_versions = {
    "microsoft.authorization/roleassignments" = "2022-04-01"
  }

  role_assignment_details = {
    for v in data.azapi_resource_action.deployed_amba_role_assignment_data.output.data : v.id => {
      resource_id = v.id
      type        = regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0]
      apiVersion  = local.role_assignment_api_versions[lower(regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0])]
    }
  }
}

action "azapi_resource_action" "amba_role_assignment_delete" {
  for_each = local.role_assignment_details

  config {
    type        = "${each.value["type"]}@${each.value["apiVersion"]}"
    resource_id = each.value["resource_id"]

    method = "DELETE"
    action = null # http request at resource

    body = {}
  }
}


######      Microsoft.ManagedIdentity/userAssignedIdentities     #####
data "azapi_resource_action" "deployed_amba_user_assigned_managed_identity_data" {
  type        = "Microsoft.ResourceGraph@2024-04-01"
  resource_id = "/providers/Microsoft.ResourceGraph"

  method = "POST"
  action = "resources"

  body = {
    query = <<-QUERY
resources
  | where type =~ 'Microsoft.ManagedIdentity/userAssignedIdentities' and tags['${var.amba_deployed_by_amba_tag_name}'] =~ 'True'
  | project id, name, principalId = properties.principalId, tenantId, subscriptionId, resourceGroup
QUERY
    managementGroups = [
      var.amba_root_management_group_name
    ]
    options = {
      resultFormat = "objectArray"
      "$top"       = 1000
    }
  }

  response_export_values = [
    "*"
  ]
}

locals {
  user_assigned_managed_identity_api_versions = {
    "microsoft.managedidentity/userassignedidentities" = "2024-04-01"
  }

  user_assigned_managed_identity_details = {
    for v in data.azapi_resource_action.deployed_amba_user_assigned_managed_identity_data.output.data : v.id => {
      resource_id = v.id
      type        = regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0]
      apiVersion  = local.user_assigned_managed_identity_api_versions[lower(regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0])]
    }
  }
}

action "azapi_resource_action" "amba_user_assigned_managed_identity_delete" {
  for_each = local.user_assigned_managed_identity_details

  config {
    type        = "${each.value["type"]}@${each.value["apiVersion"]}"
    resource_id = each.value["resource_id"]

    method = "DELETE"
    action = null # http request at resource

    body = {}
  }
}


######      Microsoft.AlertsManagement/actionRules     #####
data "azapi_resource_action" "deployed_amba_alert_processing_rule_data" {
  type        = "Microsoft.ResourceGraph@2024-04-01"
  resource_id = "/providers/Microsoft.ResourceGraph"

  method = "POST"
  action = "resources"

  body = {
    query = <<-QUERY
resources
  | where type =~ 'Microsoft.AlertsManagement/actionRules'
  | where tags['${var.amba_deployed_by_amba_tag_name}'] =~ 'True' and name startswith 'apr-AMBA-' and properties.description startswith 'AMBA Notification Assets - '
  | project id
QUERY
    managementGroups = [
      var.amba_root_management_group_name
    ]
    options = {
      resultFormat = "objectArray"
      "$top"       = 1000
    }
  }

  response_export_values = [
    "*"
  ]
}

locals {
  action_rule_api_versions = {
    "microsoft.alertsmanagement/actionrules" = "2021-08-08"
  }

  action_rule_details = {
    for v in data.azapi_resource_action.deployed_amba_alert_processing_rule_data.output.data : v.id => {
      resource_id = v.id
      type        = regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0]
      apiVersion  = local.action_rule_api_versions[lower(regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0])]
    }
  }
}

action "azapi_resource_action" "amba_alert_processing_rule_delete" {
  for_each = local.action_rule_details

  config {
    type        = "${each.value["type"]}@${each.value["apiVersion"]}"
    resource_id = each.value["resource_id"]

    method = "DELETE"
    action = null # http request at resource

    body = {}
  }
}


######      Microsoft.Insights/actionGroups     #####
data "azapi_resource_action" "deployed_amba_action_group_data" {
  type        = "Microsoft.ResourceGraph@2024-04-01"
  resource_id = "/providers/Microsoft.ResourceGraph"

  method = "POST"
  action = "resources"

  body = {
    query = <<-QUERY
resources
  | where type =~ 'Microsoft.Insights/actionGroups'
  | where tags['${var.amba_deployed_by_amba_tag_name}'] =~ 'True'
  | project id
QUERY
    managementGroups = [
      var.amba_root_management_group_name
    ]
    options = {
      resultFormat = "objectArray"
      "$top"       = 1000
    }
  }

  response_export_values = [
    "*"
  ]
}

locals {
  action_group_api_versions = {
    "microsoft.insights/actiongroups" = "2023-01-01"
  }

  action_group_details = {
    for v in data.azapi_resource_action.deployed_amba_action_group_data.output.data : v.id => {
      resource_id = v.id
      type        = regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0]
      apiVersion  = local.action_group_api_versions[lower(regex("(?i)/providers/([^/]+/[^/]+)/[^/]+/?$", v.id)[0])]
    }
  }
}

action "azapi_resource_action" "amba_action_group_delete" {
  for_each = local.action_group_details

  config {
    type        = "${each.value["type"]}@${each.value["apiVersion"]}"
    resource_id = each.value["resource_id"]

    method = "DELETE"
    action = null # http request at resource

    body = {}
  }
}


### Microsoft.Resources/resourceGroups ###
data "azapi_resource_action" "deployed_amba_resource_group_data" {
  type        = "Microsoft.ResourceGraph@2024-04-01"
  resource_id = "/providers/Microsoft.ResourceGraph"

  method = "POST"
  action = "resources"

  body = {
    query = <<-QUERY
resourcecontainers
  | where type =~ 'microsoft.resources/subscriptions/resourcegroups' and tags['${var.amba_deployed_by_amba_tag_name}'] =~ 'True'
  | project id
QUERY
    managementGroups = [
      var.amba_root_management_group_name
    ]
    options = {
      resultFormat = "objectArray"
      "$top"       = 1000
    }
  }

  response_export_values = [
    "*"
  ]
}

action "azapi_resource_action" "amba_resource_group_delete" {
  for_each = toset([for v in data.azapi_resource_action.deployed_amba_resource_group_data.output.data : v.id])

  config {
    type        = "Microsoft.Resources/resourceGroups@$2025-04-01"
    resource_id = each.key

    method = "DELETE"
    action = null # http request at resource

    body = {}
  }
}
