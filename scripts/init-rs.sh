#!/bin/bash
# Inicialización del Replica Set rs0 (MongoDB 8.2)

echo "Esperando que los nodos estén listos..."
sleep 5

echo "Iniciando Replica Set rs0..."
mongosh --host mongo-rs1:27017 --eval '
rs.initiate({
  _id: "rs0",
  members: [
    { _id: 0, host: "mongo-rs1:27017", priority: 2 },
    { _id: 1, host: "mongo-rs2:27017", priority: 1 },
    { _id: 2, host: "mongo-rs3:27017", priority: 1 }
  ]
})
'

echo "Esperando elección de Primary..."
sleep 10

echo "Estado del Replica Set:"
mongosh --host mongo-rs1:27017 --eval 'rs.status()'

echo ""
echo "Replica Set inicializado."
echo "  Primary:     mongo-rs1:27017  (puerto local 27017)"
echo "  Secondary 1: mongo-rs2:27017  (puerto local 27018)"
echo "  Secondary 2: mongo-rs3:27017  (puerto local 27019)"
