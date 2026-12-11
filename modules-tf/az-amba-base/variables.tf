variable "azure_location" {
  type        = string
  description = "Default region for resources deployed into this subscription."
}

variable "ecp_azure_root_parent_management_group_id" {
  type        = string
  description = "The management group ID of the parent management group for the ECP environment"
}

variable "ecp_deployment_alz_library" {
  type        = string
  default     = "alz"
  description = "The architecture name for the ALZ deployment ('alz' or 'slz')"
}

variable "alz_library_path_shared_rendered" {
  type        = string
  description = "Path to the rendered shared ALZ library artefacts. Used to configure the ALZ provider."
  default     = "./not-set"
}

variable "amba_root_management_group_name" {
  type        = string
  description = "The name of the pseudo-root management group for the AMBA (ALZ/SLZ) respectively ECP deployment."
}

variable "amba_resource_group_id" {
  type        = string
  description = "The resource ID of the resource group for the AMBA deployment, where byo usami resides.."
}

variable "amba_user_assigned_managed_identity_id" {
  type        = string
  description = "The resource ID of the bring-your-own user-assigned managed identity for the AMBA deployment."
}

variable "amba_deployed_by_amba_tag_name" {
  type        = string
  default     = "_deployed_by_amba"
  description = "The name of the tag used to indicate that a resource was deployed by AMBA. Defaults to '_deployed_by_amba'."
}

variable "amba_disable_tag_name" {
  type        = string
  default     = "MonitorDisable"
  description = "The name of the tag used to disable AMBA deployments. Defaults to 'MonitorDisable'. If set to 'workloadEnvironemt', monitoring will be disabled on all non-prod ECP envs."
}

variable "amba_disable_tag_values" {
  type        = list(string)
  description = "The values of the tag used to disable AMBA deployments."
  default = [
    "true",
    "Test",
    "Dev",
    "Sandbox"
  ]
}
