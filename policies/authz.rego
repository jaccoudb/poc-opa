package authz

import rego.v1

default allow := false

# =========================
# REGRA PRINCIPAL
# =========================

allow if {
    tenant_enabled
    same_tenant
    has_permission
}

# =========================
# TENANT ATIVO
# =========================

tenant_enabled if {
    data.tenants[input.tenant].enabled == true
}

# =========================
# ISOLAMENTO ENTRE TENANTS
# =========================

same_tenant if {
    input.tenant == input.resource.tenant
}

# =========================
# PERMISSÃO
# =========================

has_permission if {
    role := input.user.roles[_]

    data.permissions[input.tenant][role][input.resource.type][input.action]
}