
module "servicebus-namespace" {
  providers = {
    azurerm.private_endpoint = azurerm.private_endpoint
  }
  source              = "git@github.com:hmcts/terraform-module-servicebus-namespace?ref=4.x"
  name                = "${var.product}-servicebus-${var.env}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = var.location
  env                 = var.env
  common_tags         = local.tags
  sku                 = var.sku
}

module "servicebus-queue-request" {
  source              = "git@github.com:hmcts/terraform-module-servicebus-queue?ref=4.x"
  name                = "${var.product}-to-hmi-${var.env}"
  namespace_name      = module.servicebus-namespace.name
  resource_group_name = azurerm_resource_group.rg.name

  depends_on = [module.servicebus-namespace]
}

module "servicebus-queue-response" {
  source              = "git@github.com:hmcts/terraform-module-servicebus-queue?ref=4.x"
  name                = "${var.product}-from-hmi-${var.env}"
  namespace_name      = module.servicebus-namespace.name
  resource_group_name = azurerm_resource_group.rg.name

  depends_on = [module.servicebus-namespace]
}

output "sb_primary_send_and_listen_connection_string" {
  value     = module.servicebus-namespace.primary_send_and_listen_connection_string
  sensitive = true
}

output "sb_primary_send_and_listen_shared_access_key" {
  value     = module.servicebus-namespace.primary_send_and_listen_shared_access_key
  sensitive = true
}

resource "azurerm_key_vault_secret" "servicebus_primary_connection_string" {
  name         = "hmc-servicebus-connection-string"
  value        = module.servicebus-namespace.primary_send_and_listen_connection_string
  key_vault_id = module.vault.key_vault_id
}

resource "azurerm_key_vault_secret" "servicebus_primary_shared_access_key" {
  name         = "hmc-servicebus-shared-access-key"
  value        = module.servicebus-namespace.primary_send_and_listen_shared_access_key
  key_vault_id = module.vault.key_vault_id
}

module "servicebus-topic" {
  source              = "git@github.com:hmcts/terraform-module-servicebus-topic?ref=4.x"
  name                = "${var.product}-to-cft-${var.env}"
  namespace_name      = module.servicebus-namespace.name
  resource_group_name = azurerm_resource_group.rg.name

  depends_on = [module.servicebus-namespace]
}

module "servicebus-subscription" {
  source       = "git@github.com:hmcts/terraform-module-servicebus-subscription?ref=4.x"
  name         = "${var.product}-subs-to-cft-${var.env}"
  namespace_id = module.servicebus-namespace.id
  topic_name   = module.servicebus-topic.name

  depends_on = [module.servicebus-topic]
}

// PVP Checker's (pvp-api) subscription to hearing messages. No filter: it checks every service's in-person hearings.
// Its managed identity can only receive from this subscription, so no connection string is shared.
data "azurerm_user_assigned_identity" "pvp" {
  count = var.env == "aat" ? 1 : 0

  name                = "pvp-${var.env}-mi"
  resource_group_name = "managed-identities-${var.env}-rg"
}

module "servicebus-subscription-pvp" {
  source = "git@github.com:hmcts/terraform-module-servicebus-subscription?ref=4.x"
  count  = var.env == "aat" ? 1 : 0

  name                       = "${var.product}-to-pvp-subscription-${var.env}"
  namespace_id               = module.servicebus-namespace.id
  topic_name                 = module.servicebus-topic.name
  managed_identity_object_id = data.azurerm_user_assigned_identity.pvp[0].principal_id

  depends_on = [module.servicebus-topic]
}
