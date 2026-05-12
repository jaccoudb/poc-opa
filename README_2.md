# Exemplo Completo OPA Multi-Tenant

Este exemplo demonstra:

* OPA multi-tenant
* Policies compartilhadas
* Dados específicos por tenant
* Validação RBAC
* Isolamento entre tenants
* Atualização dinâmica de dados
* Testes locais
* Integração HTTP simples

A arquitetura será:

```text
Client -> API -> OPA
```

A API enviará:

* tenant
* usuário
* roles
* recurso
* ação

para o OPA.

---

# Estrutura do Projeto

```text
opa-multitenant/
├── docker-compose.yml
├── policies/
│   ├── authz.rego
│   └── data.json
├── tests/
│   ├── allow.json
│   └── deny.json
└── scripts/
    ├── allow.sh
    └── deny.sh
```

---

# 1. docker-compose.yml

```yaml
services:
  opa:
    image: openpolicyagent/opa:latest
    container_name: opa
    ports:
      - "8181:8181"
    command:
      - "run"
      - "--server"
      - "--log-level=debug"
      - "/policies"
    volumes:
      - ./policies:/policies
```

---

# 2. Policy Multi-Tenant

Arquivo:

```text
policies/authz.rego
```

```rego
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
```

---

# 3. Dados Multi-Tenant

Arquivo:

```text
policies/data.json
```

```json
{
  "tenants": {
    "empresa-a": {
      "enabled": true,
      "features": {
        "advancedReports": true
      }
    },
    "empresa-b": {
      "enabled": true,
      "features": {
        "advancedReports": false
      }
    }
  },
  "permissions": {
    "empresa-a": {
      "ADMIN": {
        "invoice": {
          "read": true,
          "create": true,
          "delete": true,
          "approve": true
        }
      },
      "USER": {
        "invoice": {
          "read": true
        }
      }
    },
    "empresa-b": {
      "MANAGER": {
        "invoice": {
          "read": true,
          "approve": true
        }
      },
      "USER": {
        "invoice": {
          "read": true
        }
      }
    }
  }
}
```

---

# 4. Input Permitido

Arquivo:

```text
tests/allow.json
```

```json
{
  "input": {
    "tenant": "empresa-a",
    "user": {
      "id": "u1",
      "roles": ["ADMIN"]
    },
    "resource": {
      "tenant": "empresa-a",
      "type": "invoice",
      "owner": "u1"
    },
    "action": "approve"
  }
}
```

---

# 5. Input Negado

Arquivo:

```text
tests/deny.json
```

```json
{
  "input": {
    "tenant": "empresa-a",
    "user": {
      "id": "u2",
      "roles": ["USER"]
    },
    "resource": {
      "tenant": "empresa-b",
      "type": "invoice",
      "owner": "u3"
    },
    "action": "delete"
  }
}
```

Esse teste será negado porque:

* tenant diferente
* role USER não pode deletar

---

# 6. Script de Teste Permitido

Arquivo:

```text
scripts/allow.sh
```

```bash
curl -X POST \
  http://localhost:8181/v1/data/authz/allow \
  -H "Content-Type: application/json" \
  -d @tests/allow.json
```

---

# 7. Script de Teste Negado

Arquivo:

```text
scripts/deny.sh
```

```bash
curl -X POST \
  http://localhost:8181/v1/data/authz/allow \
  -H "Content-Type: application/json" \
  -d @tests/deny.json
```

---

# 8. Subindo o Ambiente

## Subir OPA

```bash
docker compose up
```

---

# 9. Testando

## Cenário Permitido

```bash
bash scripts/allow.sh
```

Resposta:

```json
{
  "result": true
}
```

---

## Cenário Negado

```bash
bash scripts/deny.sh
```

Resposta:

```json
{
  "result": false
}
```

---

# 10. Entendendo o Fluxo

## Request

A aplicação envia:

```json
{
  "input": {
    "tenant": "empresa-a",
    "user": {
      "roles": ["ADMIN"]
    },
    "resource": {
      "tenant": "empresa-a",
      "type": "invoice"
    },
    "action": "approve"
  }
}
```

---

## OPA Avalia

### 1. Tenant está ativo?

```rego
tenant_enabled
```

---

### 2. Tenant do usuário é o mesmo do recurso?

```rego
same_tenant
```

---

### 3. Role possui permissão?

```rego
has_permission
```

---

# 11. Atualizando Dados Dinamicamente

Você pode atualizar dados sem reiniciar o OPA.

---

# Exemplo

## Adicionar permissão

```bash
curl -X PUT \
  http://localhost:8181/v1/data/permissions/empresa-a/USER/invoice/delete \
  -H "Content-Type: application/json" \
  -d 'true'
```

Agora USER poderá deletar invoices.

---

# 12. Verificando os Dados

```bash
curl http://localhost:8181/v1/data
```

---

# 13. Feature Flags por Tenant

Você pode criar rules:

```rego
advanced_reports_enabled if {
    data.tenants[input.tenant].features.advancedReports == true
}
```

---

# 14. Exemplo de Retorno Complexo

OPA pode retornar mais que boolean.

---

## Nova Rule

```rego
package authz

result := {
    "allow": allow,
    "tenant": input.tenant,
    "roles": input.user.roles
}
```

---

## Chamada

```bash
curl -X POST \
  http://localhost:8181/v1/data/authz/result \
  -H "Content-Type: application/json" \
  -d @tests/allow.json
```

---

## Resposta

```json
{
  "result": {
    "allow": true,
    "tenant": "empresa-a",
    "roles": ["ADMIN"]
  }
}
```

---

# 15. Integração com JWT

Normalmente a API extrai:

```json
{
  "sub": "123",
  "tenant": "empresa-a",
  "roles": ["ADMIN"]
}
```

E envia ao OPA.

---

# 16. Exemplo Spring Boot

## Dependência Maven

```xml
<dependency>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-webflux</artifactId>
</dependency>
```

---

# Cliente OPA

```java
@Service
public class OpaService {

    private final WebClient webClient;

    public OpaService(WebClient.Builder builder) {
        this.webClient = builder
                .baseUrl("http://localhost:8181")
                .build();
    }

    public Mono<Boolean> checkAccess(Map<String, Object> input) {

        Map<String, Object> body = Map.of(
                "input", input
        );

        return webClient.post()
                .uri("/v1/data/authz/allow")
                .bodyValue(body)
                .retrieve()
                .bodyToMono(Map.class)
                .map(response -> (Boolean) response.get("result"));
    }
}
```

---

# Exemplo de Uso

```java
Map<String, Object> input = Map.of(
        "tenant", "empresa-a",
        "user", Map.of(
                "id", "u1",
                "roles", List.of("ADMIN")
        ),
        "resource", Map.of(
                "tenant", "empresa-a",
                "type", "invoice"
        ),
        "action", "approve"
);
```

---

# 17. Estrutura Enterprise Recomendada

```text
Gateway
   |
   v
OPA Sidecar
   |
   v
Microservice
```

---

# 18. Arquitetura com Keycloak

```text
Keycloak
   |
JWT com tenant
   |
Gateway
   |
OPA
   |
API
```

---

# 19. Próximos Passos

Depois desse exemplo, você pode evoluir para:

* bundles
* GitOps
* OPA sidecar
* Kubernetes Gatekeeper
* ABAC
* ReBAC
* row-level filtering
* partial evaluation
* data filtering
* multi-realm auth
* dynamic policies

---

# 20. Playground

Você pode testar policies online:

* [https://play.openpolicyagent.org/](https://play.openpolicyagent.org/)

---

# 21. Comandos Úteis

## Logs do OPA

```bash
docker logs -f opa
```

---

## Entrar no container

```bash
docker exec -it opa sh
```

---

## Ver policies carregadas

```bash
curl http://localhost:8181/v1/policies
```

---

# 22. Resumo da Arquitetura

## Policies

Contêm lógica.

---

## Data

Contém:

* tenants
* permissões
* feature flags
* roles
* configurações

---

## Input

Contém contexto da requisição.

---

## OPA

Decide:

```text
allow / deny
```
