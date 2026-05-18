#!/bin/bash
# =============================================================
#  install-agents.sh
#  Instala y arranca el MongoDB Automation Agent en los 3
#  nodos del Replica Set. Ejecútalo DESPUÉS de registrar la
#  cuenta admin en Ops Manager y generar una API Key.
#
#  Uso:
#    MMS_GROUP_ID=<project-id> \
#    AGENT_API_KEY=<api-key>   \
#    ./scripts/install-agents.sh
#
#  Variables opcionales:
#    MMS_BASE_URL   (default: http://host.docker.internal:8080)
#    DEB_FILE       (ruta explícita al .deb del agente)
# =============================================================
set -euo pipefail

MMS_BASE_URL="${MMS_BASE_URL:-http://host.docker.internal:8080}"
MMS_GROUP_ID="${MMS_GROUP_ID:?❌ Falta MMS_GROUP_ID. Ver README para obtenerlo.}"
AGENT_API_KEY="${AGENT_API_KEY:?❌ Falta AGENT_API_KEY. Ver README para generarlo.}"

CONTAINERS=(mongo-rs1 mongo-rs2 mongo-rs3)
AGENT_BIN="/opt/mongodb-mms-automation/bin/mongodb-mms-automation-agent"
AGENT_CONFIG="/etc/mongodb-mms/automation-agent.config"
AGENT_LOG="/var/log/mongodb-mms-automation/automation-agent.log"

# ── Localizar el .deb ───────────────────────────────────────────
if [ -n "${DEB_FILE:-}" ]; then
  if [ ! -f "$DEB_FILE" ]; then
    echo "❌ El fichero indicado en DEB_FILE no existe: $DEB_FILE"
    exit 1
  fi
else
  DEB_FILE=$(find . -maxdepth 2 -name "mongodb-mms-automation-agent-manager_*_arm64.ubuntu2404.deb" | sort -V | tail -1)
  if [ -z "$DEB_FILE" ]; then
    echo "❌ No se encuentra el .deb del agente."
    echo ""
    echo "Descárgalo desde Ops Manager UI:"
    echo "  http://localhost:8080 → Deployment → Agents → Downloads"
    echo "  Selecciona: Ubuntu 24.04 / ARM64"
    echo ""
    echo "O descárgalo directamente (sustituye la versión si es necesario):"
    echo "  curl -LO 'https://downloads.mongodb.com/on-prem-mms/automation-agent/automation-agent-mongodb-enterprise_108.0.23.8997-1_arm64.ubuntu2404.deb'"
    exit 1
  fi
fi

echo "✔ Usando agente: $DEB_FILE"
echo "✔ MMS_BASE_URL:  $MMS_BASE_URL"
echo "✔ MMS_GROUP_ID:  $MMS_GROUP_ID"
echo ""

# ── Instalar en cada contenedor ─────────────────────────────────
for C in "${CONTAINERS[@]}"; do
  echo "══════════════════════════════════════"
  echo " Instalando en $C"
  echo "══════════════════════════════════════"

  # 1. Parar agente anterior si existe
  docker exec "$C" bash -c "pkill -f mongodb-mms-automation-agent 2>/dev/null || true; sleep 1"
  docker exec "$C" bash -c "rm -f /tmp/mongodb-mms-automation.lock /tmp/mongodb-mms-automation-cluster-backup.json 2>/dev/null || true"

  # 2. Copiar e instalar el .deb
  echo "  → Copiando paquete .deb..."
  docker cp "$DEB_FILE" "$C:/tmp/agent.deb"

  echo "  → Instalando paquete..."
  docker exec "$C" bash -c "dpkg -i /tmp/agent.deb > /dev/null 2>&1"

  # 3. Escribir fichero de configuración
  echo "  → Escribiendo configuración..."
  docker exec "$C" bash -c "
mkdir -p /etc/mongodb-mms /var/log/mongodb-mms-automation
cat > $AGENT_CONFIG << EOF
mmsBaseUrl=$MMS_BASE_URL
mmsGroupId=$MMS_GROUP_ID
agentApiKey=$AGENT_API_KEY
logFile=$AGENT_LOG
EOF
"

  # 4. Ajustar propietario (mongod y agente deben correr como el mismo usuario)
  echo "  → Ajustando permisos (usuario mongodb)..."
  docker exec "$C" bash -c "
    chown -R mongodb:mongodb /opt/mongodb-mms-automation /etc/mongodb-mms /var/log/mongodb-mms-automation 2>/dev/null || true
  "

  # 5. Arrancar agente como usuario mongodb
  echo "  → Arrancando agente..."
  docker exec -d --user mongodb "$C" "$AGENT_BIN" -f "$AGENT_CONFIG"

  echo "  ✓ $C — agente arrancado"
  echo ""
done

echo "═══════════════════════════════════════════════════"
echo " Instalación completada en los 3 nodos."
echo ""
echo " Espera ~30 segundos y comprueba en Ops Manager:"
echo "   http://localhost:8080 → Deployment → Agents"
echo " Los 3 agentes deberían aparecer en verde."
echo "═══════════════════════════════════════════════════"
