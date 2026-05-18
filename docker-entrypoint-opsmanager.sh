#!/bin/bash
# =============================================================
#  Entrypoint para Ops Manager 8.0 en Docker
# =============================================================
set -e

APP_DIR=/mongodb-mms
KEY_PATH="${HOME}/.mongodb-mms/gen.key"
LOG_FILE="${APP_DIR}/logs/mms0.log"

cleanup() {
    echo "[opsmanager] Deteniendo Ops Manager..."
    "${APP_DIR}/bin/mongodb-mms" stop 2>/dev/null || true
    exit 0
}
trap cleanup SIGTERM SIGINT

# Crear directorios necesarios
mkdir -p "${APP_DIR}/logs" "${APP_DIR}/tmp" "$(dirname ${KEY_PATH})"

# Generar clave de cifrado si no existe
if [ ! -f "${KEY_PATH}" ]; then
    echo "[opsmanager] Generando clave de cifrado..."
    "${APP_DIR}/bin/mms-gen-key" -f "${KEY_PATH}"
fi

echo "[opsmanager] Iniciando Ops Manager 8.0 (emulado amd64 — primer arranque puede tardar 5-10 min)..."
"${APP_DIR}/bin/mongodb-mms" start

# Esperar a que aparezca el fichero de log (máx 3 min)
echo "[opsmanager] Esperando logs en ${LOG_FILE}..."
WAIT=0
until [ -f "${LOG_FILE}" ] || [ $WAIT -ge 180 ]; do
    sleep 3
    WAIT=$((WAIT + 3))
done

if [ ! -f "${LOG_FILE}" ]; then
    echo "[opsmanager] ADVERTENCIA: log no encontrado tras ${WAIT}s. Comprueba docker logs ops-manager"
    sleep infinity &
    wait $!
fi

echo "[opsmanager] Ops Manager arrancado. Accede a http://localhost:8080"
tail -f "${LOG_FILE}" &
TAIL_PID=$!
wait $TAIL_PID
