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
  description = "The name of the root management group for the AMBA (ALZ/SLZ) deployment."
}

variable "amba_resource_group_id" {
  type        = string
  description = "The resource ID of the resource group for the AMBA deployment."
}

variable "amba_user_assigned_managed_identity_id" {
  type        = string
  description = "The resource ID of the user-assigned managed identity for the AMBA deployment."
}
