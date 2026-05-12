Vou te mostrar um exemplo mais próximo de produção usando o [Open Policy Agent (OPA)](https://www.openpolicyagent.org?utm_source=chatgpt.com) com:

* autenticação
* RBAC
* contexto do recurso
* dados externos
* políticas modulares
* decisão explicável
* multi-tenant

---

# Cenário

Imagine uma API SaaS de gestão financeira.

Usuários:

* admin
* manager
* analyst

Recursos:

* invoices
* reports
* payroll

Regras:

* admin faz tudo
* manager acessa apenas empresa dele
* analyst só leitura
* payroll é sensível
* acesso depende do horário
* acesso depende do IP
* tenant isolation obrigatório

---

# Estrutura

```text
project/
├── policies/
│   ├── authz.rego
│   ├── roles.rego
│   ├── network.rego
│   └── time.rego
│
├── data/
│   └── data.json
│
└── input.json
```

---

# data.json

Esse é o “contexto organizacional”.

```json id="h9s74k"
{
  "users": {
    "alice": {
      "role": "admin",
      "tenant": "acme"
    },
    "bob": {
      "role": "manager",
      "tenant": "acme"
    },
    "charlie": {
      "role": "analyst",
      "tenant": "globex"
    }
  },

  "permissions": {
    "admin": ["read", "write", "delete"],
    "manager": ["read", "write"],
    "analyst": ["read"]
  },

  "sensitive_resources": [
    "payroll"
  ],

  "allowed_ips": [
    "10.0.0.1",
    "10.0.0.2"
  ]
}
```

---

# input.json

Esse é o evento atual sendo avaliado.

```json id="vvt4x8"
{
  "user": "bob",

  "action": "write",

  "resource": {
    "type": "invoice",
    "tenant": "acme"
  },

  "request": {
    "ip": "10.0.0.1",
    "time": "2026-05-08T14:00:00Z"
  }
}
```

---

# roles.rego

```rego id="8vuh1u"
package policies.roles

default allowed = false

allowed {
  user := data.users[input.user]

  perms := data.permissions[user.role]

  input.action in perms
}
```

---

# tenant isolation

```rego id="2pf2nk"
package policies.tenant

default valid_tenant = false

valid_tenant {
  user := data.users[input.user]

  user.tenant == input.resource.tenant
}
```

---

# network.rego

```rego id="3p2x0z"
package policies.network

default trusted_network = false

trusted_network {
  input.request.ip in data.allowed_ips
}
```

---

# time.rego

Bloqueia acesso fora do horário comercial.

```rego id="8t77y5"
package policies.time

default business_hours = false

business_hours {
  hour := time.clock([input.request.time])[0]

  hour >= 8
  hour <= 18
}
```

---

# authz.rego

Policy principal.

```rego id="v6h2jx"
package policies.authz

import data.policies.roles
import data.policies.tenant
import data.policies.network
import data.policies.time

default allow = false

allow {
  roles.allowed
  tenant.valid_tenant
  network.trusted_network
  time.business_hours
  not sensitive_block
}

sensitive_block {
  input.resource.type in data.sensitive_resources
  data.users[input.user].role != "admin"
}
```

---

# Rodando localmente

## Iniciar OPA

```bash id="jvsx32"
opa run \
  --server \
  policies/ \
  data/
```

---

# Consultando

```bash id="vv8t9e"
curl -X POST \
  localhost:8181/v1/data/policies/authz/allow \
  -H "Content-Type: application/json" \
  -d @input.json
```

Resposta:

```json id="ehlb0z"
{
  "result": true
}
```

---

# Exemplo de bloqueio

Se mudar:

```json id="f6g91j"
"resource": {
  "type": "payroll"
}
```

Resultado:

```json id="kk13n0"
{
  "result": false
}
```

porque payroll é sensível.

---

# Como os dados chegam no OPA em produção

Normalmente:

## API Gateway

Exemplo:

* Kong
* Envoy
* NGINX
* Istio

Envia:

```json id="f6gl9x"
{
  "jwt": "...",
  "path": "/finance/payroll",
  "method": "POST",
  "user": "bob"
}
```

OPA responde:

* allow/deny
* filtros
* masking
* claims adicionais

---

# Integração real com JWT

Você pode validar token:

```rego id="u4i7n4"
token := io.jwt.decode_verify(
  input.token,
  {"secret": "mysecret"}
)
```

Extrair claims:

```rego id="8j2i9s"
role := token.payload.role
```

---

# Partial Evaluation (muito importante)

OPA consegue pré-compilar partes da policy.

Isso reduz custo de execução em:

* microservices
* edge
* gateways
* Kubernetes admission

---

# Explicabilidade

OPA consegue mostrar:

* quais regras bateram
* por que negou
* árvore de decisão

Exemplo:

```bash id="we6v4o"
opa eval \
  --explain=full \
  --input input.json \
  --data policies \
  "data.policies.authz.allow"
```

Isso é excelente para:

* auditoria
* compliance
* debugging

---

# Casos reais onde OPA é forte

## Kubernetes

Com [Gatekeeper](https://open-policy-agent.github.io/gatekeeper/website/docs/?utm_source=chatgpt.com):

* bloquear containers privileged
* exigir limits/requests
* impedir latest tag
* validar labels

---

## FinOps

* controle de custo cloud
* impedir recursos caros
* regras multi-cloud

---

## APIs

* RBAC
* ABAC
* tenant isolation
* feature flags

---

## Segurança

* zero trust
* autorização contextual
* policy-as-code

---

# O que empresas normalmente fazem errado

## 1. Colocam lógica de negócio inteira no Rego

OPA deve:

* autorizar
* validar
* decidir

Não substituir aplicação.

---

## 2. Input gigante

Mandam payloads enormes.

Ideal:

* input enxuto
* contexto relevante

---

## 3. Dados desatualizados

Tenant/role stale → falhas graves.

Solução:

* bundles
* cache invalidation
* refresh controlado

---

# Arquitetura madura

Fluxo típico:

```text
Client
   ↓
API Gateway
   ↓
OPA Sidecar
   ↓
Decision
   ↓
Microservice
```

OPA vira:

* engine central de autorização
* policy layer desacoplada
* compliance engine

---

# Próximo nível

Se quiser, eu também posso te mostrar:

1. OPA + Kubernetes Gatekeeper real
2. OPA + JWT + Keycloak
3. OPA + Envoy sidecar
4. OPA com policies avançadas ABAC
5. OPA consumindo PostgreSQL/Redis
6. OPA com bundles remotos
7. Testes automatizados de policies
8. Estrutura enterprise de policies
9. Debugging avançado em Rego
10. Benchmark de performance do OPA
