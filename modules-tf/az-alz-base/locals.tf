locals {

  alz_parent_management_group_resource_name = basename(var.alz_parent_management_group_resource_id)

  policy_private_dns_zones_not_supported = []

  policy_private_dns_zones_not_in_alz = [
    # DNS zones not (yet) implemented in ALZ 'Deploy-Private-DNS-Zones' policy initiative
    #     but created by 'avm-ptn-network-private-link-private-dns-zones' module
    #          --> withdrawn as of 2.6.2: the custom ECP policy initiative 'ECP-Deploy-Private-DNS-Z'
    #     as of policy version:  2.6.2 (ALZ 2026.12.1)
    #     and AVM version:       0.24.0

    "azure_attestation",                 # privatelink.attest.azure.net"
    "azure_avd_global",                  # privatelink-global.wvd.microsoft.com"
    "azure_container_apps",              # privatelink.{regionName}.azurecontainerapps.io"
    "azure_cosmos_db_analytical",        # privatelink.analytics.cosmos.azure.com"
    "azure_cosmos_db_mongo_vcore",       # privatelink.mongocluster.cosmos.azure.com"
    "azure_event_grid_mqtt",             # privatelink.ts.eventgrid.azure.net"
    "azure_event_hubs_partitioned",      # privatelink.eventhubs.azure.net"
    "azure_fabric",                      # privatelink.fabric.microsoft.com"
    "azure_iot_hub_update",              # privatelink.api.adu.microsoft.com"
    "azure_managed_prometheus",          # privatelink.{regionName}.prometheus.monitor.azure.com"
    "azure_maria_db_server",             # privatelink.mariadb.database.azure.com"
    "azure_power_bi_power_query",        # privatelink.tip1.powerquery.microsoft.com"
    "azure_purview_service",             # privatelink.purview-service.microsoft.com"
    "azure_redis_enterprise",            # privatelink.redisenterprise.cache.azure.net"
    "azure_service_bus_partitioned",     # privatelink.servicebus.azure.net"
    "azure_static_web_apps",             # privatelink.azurestaticapps.net"
    "azure_static_web_apps_partitioned", # privatelink.{partitionId}.azurestaticapps.net"
    "azure_synapse"                      # privatelink.azuresynapse.net"
  ]

  policy_private_dns_zones_to_skip = compact(distinct(concat(
    local.policy_private_dns_zones_not_in_alz,
    local.policy_private_dns_zones_not_supported
  )))

  policy_default_values_private_dns_zones = {
    for key, val in var.private_dns_zone_configuration :
    "private_dns_zone_id_${key}" => jsonencode(
      {
        value = "${val}"
      }
    )
    if contains(local.policy_private_dns_zones_to_skip, key) == false
  }

  # this is for output only
  policy_default_values_private_dns_zones_not_in_alz = {
    for key, val in var.private_dns_zone_configuration :
    "private_dns_zone_id_${key}" => jsonencode(
      {
        value = "${val}"
      }
    )
    if contains(local.policy_private_dns_zones_not_in_alz, key) == true
  }
  slz_allowed_locations_lower = try([for loc in var.slz_allowed_locations : lower(loc)], [
    "austriaeast",
    "belgiumcentral",
    "denmarkeast",
    "francecentral",
    "francesouth",
    "germanywestcentral",
    "germanynorth",
    "global",
    "italynorth",
    "northeurope",
    "norwayeast",
    "norwaywest",
    "polandcentral",
    "spaincentral",
    "swedencentral",
    "switzerlandnorth",
    "switzerlandwest",
    "westeurope",
    # "uksouth",
    # "ukwest"
  ])
}

output "policy_default_values_private_dns_zones_not_in_alz" {
  value = local.policy_default_values_private_dns_zones_not_in_alz
}
