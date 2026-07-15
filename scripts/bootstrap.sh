#!/usr/bin/env bash
# =============================================================================
# Bootstrap — Inicialización del entorno Data Mesh (Linux / macOS)
# =============================================================================

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SQL_FILE="$(dirname "$0")/bootstrap.sql"
SKIP_DBT=false

while [[ $# -gt 0 ]]; do
    case "$1" in
        --skip-dbt) SKIP_DBT=true; shift ;;
        *) echo "Opción desconocida: $1"; exit 1 ;;
    esac
done

wait_trino() {
    echo "Esperando a que Trino esté disponible..."
    for i in $(seq 1 30); do
        if curl -sf "http://localhost:8080/v1/info" > /dev/null 2>&1; then
            echo "Trino listo."
            return 0
        fi
        sleep 5
    done
    echo "Error: Trino no respondió. Ejecuta: docker compose ps"
    exit 1
}

run_bootstrap_sql() {
    echo "Ejecutando bootstrap SQL..."
    if ! docker ps --filter "name=trino" --format "{{.Names}}" | grep -q trino; then
        echo "Error: contenedor 'trino' no está en ejecución."
        exit 1
    fi
    docker exec -i trino trino --server http://localhost:8080 --catalog minio < "$SQL_FILE"
    echo "Bootstrap SQL completado."
}

run_ventas_dbt() {
    local ventas_dir="$ROOT_DIR/domains/ventas/dbt"
    if ! command -v dbt &> /dev/null; then
        echo "dbt no encontrado. Instala con: pip install dbt-trino"
        return 0
    fi
    echo "Ejecutando modelos dbt del dominio Ventas..."
    export DBT_PROFILES_DIR="$ventas_dir"
    (cd "$ventas_dir" && dbt debug && dbt run && dbt test)
    echo "Pipeline dbt Ventas completado."
}

wait_trino
run_bootstrap_sql
if [[ "$SKIP_DBT" == "false" ]]; then
    run_ventas_dbt
fi

echo ""
echo "Entorno listo. Consultas de ejemplo:"
echo "  SELECT * FROM minio.domain_ventas.raw_pedidos LIMIT 5;"
echo "  SELECT * FROM minio.domain_ventas_staging.stg_pedidos LIMIT 5;"
echo "  SELECT * FROM minio.domain_ventas_marts.fct_ventas_diarias;"
