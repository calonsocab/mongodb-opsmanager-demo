# MongoDB Replica Set + Ops Manager — Entorno de Demo Local

Despliegue local completo de un **Replica Set MongoDB 8.2** (3 nodos) gestionado por **MongoDB Ops Manager 8.0**, todo ejecutado en Docker. Orientado a demostraciones técnicas: monitorización en tiempo real, topología de RS, gestión de agentes.

---

## Arquitectura

```
┌──────────────────────────────────────────────────────────┐
│                     Docker Desktop                       │
│                (red interna 172.21.0.0/24)               │
│                                                          │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐      │
│  │  mongo-rs1  │  │  mongo-rs2  │  │  mongo-rs3  │      │
│  │  :27017     │  │  :27018     │  │  :27019     │      │
│  │  PRIMARY    │  │  SECONDARY  │  │  SECONDARY  │      │
│  │  mongo:8.2  │  │  mongo:8.2  │  │  mongo:8.2  │      │
│  │  [Agent]    │  │  [Agent]    │  │  [Agent]    │      │
│  └──────┬──────┘  └──────┬──────┘  └──────┬──────┘      │
│         └────────────────┴─────────────────┘             │
│                          │ Replica Set rs0                │
│                          │ reporta a                      │
│  ┌───────────────────────▼───────────────────────────┐   │
│  │               ops-manager :8080                   │   │
│  │           MongoDB Ops Manager 8.0                 │   │
│  │           (imagen amd64, emulada QEMU)            │   │
│  │                                                   │   │
│  │  ┌─────────────────────────────────────────────┐  │   │
│  │  │        opsmanager-appdb :27020              │  │   │
│  │  │        Application DB (mongo:8.0)           │  │   │
│  │  └─────────────────────────────────────────────┘  │   │
│  └───────────────────────────────────────────────────┘   │
└──────────────────────────────────────────────────────────┘
              │
              ▼  acceso desde el host Mac
        http://localhost:8080   ← Ops Manager UI
        localhost:27017         ← PRIMARY del RS
```

---

## Conceptos clave

### Replica Set (RS)
Un RS es un grupo de instancias `mongod` que mantienen el mismo conjunto de datos. Uno es **PRIMARY** (acepta escrituras) y el resto **SECONDARY** (replican y pueden atender lecturas). Si el PRIMARY cae, los nodos realizan una **elección automática** — sin intervención manual.

En este demo: `rs0` tiene 3 miembros. `mongo-rs1` tiene prioridad 2 (preferido como PRIMARY), `mongo-rs2` y `mongo-rs3` tienen prioridad 1 (SECONDARY).

### Ops Manager
Plataforma web MongoDB para **monitorizar, automatizar y hacer backup** de despliegues on-premise. Sus componentes:

| Componente | Función |
|---|---|
| **Ops Manager (app web)** | UI + API REST. Recibe datos de agentes, permite operar el RS |
| **Application Database (AppDB)** | MongoDB donde Ops Manager guarda su propio estado. Máx versión soportada: MongoDB 8.0 (no 8.2+) |
| **Automation Agent** | Proceso ligero en cada nodo. Reporta el estado de `mongod` y ejecuta órdenes de automatización |

### Por qué amd64 en Apple Silicon
Ops Manager no tiene build nativa para ARM64. La imagen Docker se construye `--platform linux/amd64` y Docker Desktop la ejecuta mediante **emulación QEMU**. Transparente pero lento: primer arranque 5-10 minutos.

### Por qué el usuario del agente importa
El Automation Agent debe correr como el **mismo usuario de SO que `mongod`**. En `mongo:8.2`, `mongod` corre como `mongodb` (UID 999). El script de instalación arranca el agente con `--user mongodb` para garantizar que coincidan.

---

## Prerequisitos

| Requisito | Notas |
|---|---|
| Docker Desktop 4.x+ | Con soporte QEMU habilitado (por defecto en Mac) |
| 4+ cores / 8 GB RAM libres | Ops Manager consume ~2 GB heap |
| ~15 GB disco libre | `mongodb-mms` (~300 MB) + imágenes Docker |
| `mongosh` (opcional) | Para verificar el RS desde el terminal |

---

## Instalación paso a paso

### 1. Clonar el repositorio

```bash
git clone https://github.com/calonsocab/mongodb-opsmanager-demo.git
cd mongodb-opsmanager-demo
```

### 2. Descargar Ops Manager 8.0

El binario no está en el repo. Descárgalo desde MongoDB y extráelo en la raíz del proyecto:

1. Ve a: **https://www.mongodb.com/try/download/ops-manager**
2. Selecciona: **Version 8.0.x · Platform: Linux x64 · Package: tar.gz**
3. Descarga y extrae en la raíz del proyecto:

```bash
# Ajusta el nombre del fichero a la versión descargada
tar -xzf mongodb-mms-8.0.*.x86_64.tar.gz

# Verifica que existe el binario principal
ls mongodb-mms/bin/mongodb-mms
```

### 3. Descargar el Automation Agent (ARM64 / Ubuntu 24.04)

El agente se instala dentro de los contenedores del RS. Necesitas la versión **Ubuntu 24.04 / ARM64**:

```bash
# Versión del agente compatible con Ops Manager 8.0.23
# (encuéntrala en OM UI → Deployment → Agents → Downloads después del paso 5)
curl -LO "https://downloads.mongodb.com/on-prem-mms/automation-agent/\
automation-agent-mongodb-enterprise_108.0.23.8997-1_arm64.ubuntu2404.deb"
```

> El script `install-agents.sh` buscará automáticamente cualquier `*arm64.ubuntu2404.deb` en el directorio actual.

### 4. Arrancar el entorno

```bash
docker compose up -d
```

Se levantan:
- `mongo-rs1/rs2/rs3` — nodos del RS (~10s)
- `mongo-init` — inicializa el RS automáticamente y termina
- `opsmanager-appdb` — Application Database de Ops Manager
- `ops-manager` — Ops Manager (**primer arranque: 5-10 min**)

Verificar estado:

```bash
docker compose ps
```

Esperar a que Ops Manager esté listo:

```bash
# Cuando aparezca "DiagnosticsSvc" ya está operativo
docker logs -f ops-manager | grep -m1 "DiagnosticsSvc"
```

### 5. Registrar la cuenta admin

1. Abre **http://localhost:8080**
2. Completa el asistente de primer arranque:
   - **Email**: `admin@demo.local`
   - **Password**: `admin1234?` (o el que prefieras)
   - **First name**: `admin`
3. Omite la configuración de SMTP (no necesaria para demo)
4. Crea una organización y un proyecto (nombres libres)

### 6. Obtener el Project ID y generar una API Key

**Project ID** — visible en la URL de Ops Manager:
```
http://localhost:8080/v2/6a0b4aa520cd17313d61906d#/...
                         ^^^^^^^^^^^^^^^^^^^^^^^^
                         este es tu Project ID
```

**API Key** — para que los agentes se autentiquen:
1. Ve a: **Deployment → Agents → Agent API Keys**
2. Haz clic en **Generate** → pon un nombre (p.ej. `demo-rs-agents`)
3. Copia la key generada

### 7. Instalar los agentes en los nodos del RS

```bash
chmod +x scripts/install-agents.sh

MMS_GROUP_ID="<tu-project-id>" \
AGENT_API_KEY="<tu-api-key>"   \
./scripts/install-agents.sh
```

Espera ~30 segundos. En **http://localhost:8080 → Deployment → Agents** los 3 agentes deben aparecer en verde.

### 8. Importar el Replica Set en Ops Manager

1. Ve a: **Deployment → Processes**
2. Haz clic en: **"Manage your existing deployment."**
3. Sigue el asistente:

| Paso | Acción |
|---|---|
| Install Agents | Agents ya verificados → *Continue* |
| Set up Monitoring | Espera verificación → *Continue* |
| Set up connection | Seed node: `mongo-rs1:27017` → *Verify connection* → *Next* |
| Discovering deployment | Espera ~30s → *Continue* |
| Operational Monitoring | *Enable Operational Monitoring* |
| Install Automation Agents | *Next* → marca checkbox de prerrequisitos |

4. Ve a **Deployment → Processes** → verás `rs0` con los 3 nodos monitorizados

---

## Verificación

### Terminal

```bash
# Estado del Replica Set
docker exec mongo-rs1 mongosh --quiet --eval \
  "rs.status().members.map(m => m.name + ' → ' + m.stateStr)"

# Salida esperada:
# [ 'mongo-rs1:27017 → PRIMARY',
#   'mongo-rs2:27017 → SECONDARY',
#   'mongo-rs3:27017 → SECONDARY' ]
```

### Ops Manager UI

**http://localhost:8080 → Deployment → Processes → rs0**

Debes ver los 3 nodos con ping verde y gráficas de Connections / Operations en tiempo real.

---

## Credenciales de demo

| Recurso | Valor |
|---|---|
| Ops Manager UI | http://localhost:8080 |
| Usuario admin | `admin@demo.local` |
| Password | `admin1234?` |
| PRIMARY | `mongosh mongodb://localhost:27017` |
| SECONDARY 1 | `mongosh mongodb://localhost:27018` |
| SECONDARY 2 | `mongosh mongodb://localhost:27019` |

---

## Gestión del entorno

```bash
# Parar todo (conserva datos)
docker compose down

# Parar y borrar todos los datos (empezar desde cero)
docker compose down -v

# Logs de Ops Manager
docker logs -f ops-manager

# Logs del agente en mongo-rs1
docker exec mongo-rs1 tail -f /var/log/mongodb-mms-automation/automation-agent.log

# Reiniciar solo Ops Manager
docker compose restart ops-manager
```

---

## Troubleshooting

### Ops Manager tarda mucho en arrancar
Normal en el primer arranque: emulación QEMU en Apple Silicon tarda 5-10 min. En arranques sucesivos ~2 min.

### Los agentes no aparecen en verde
```bash
# Verificar que el proceso corre
docker exec mongo-rs1 pgrep -a -f mongodb-mms-automation-agent

# Revisar logs del agente
docker exec mongo-rs1 tail -50 /var/log/mongodb-mms-automation/automation-agent.log
```

### Error "Mongod is running as a different UID than Automation"
El agente se inició como `root`. Corrección:

```bash
docker exec mongo-rs1 pkill -f mongodb-mms-automation-agent
docker exec mongo-rs1 rm -f /tmp/mongodb-mms-automation.lock
docker exec -d --user mongodb mongo-rs1 \
  /opt/mongodb-mms-automation/bin/mongodb-mms-automation-agent \
  -f /etc/mongodb-mms/automation-agent.config
```

### Conflicto de subred Docker
Si otra red Docker usa `172.21.0.0/24`, edita `docker-compose.yml` y cambia la subred (y todas las `ipv4_address`) a un rango libre como `172.22.0.0/24`.

---

## Stack

| Componente | Versión | Fuente |
|---|---|---|
| MongoDB RS nodes | 8.2.x | `mongo:8.2` (Docker Hub) |
| MongoDB AppDB | 8.0.x | `mongo:8.0` (Docker Hub) |
| Ops Manager | 8.0.23 | tar.gz linux/amd64 de mongodb.com |
| Automation Agent | 108.0.23.8997 | .deb arm64 ubuntu2404 de mongodb.com |
| Base OS (OM container) | Ubuntu 22.04 | `ubuntu:22.04` |
