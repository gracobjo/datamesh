# =============================================================================
# Bootstrap — Inicialización del entorno Data Mesh (Windows / PowerShell)
# =============================================================================
# Crea esquemas y tablas de prueba en Trino y, opcionalmente, ejecuta dbt
# del dominio Ventas.
# =============================================================================

param(
    [switch]$SkipDbt
)

$ErrorActionPreference = "Stop"
$RootDir = Split-Path -Parent $PSScriptRoot
$SqlFile = Join-Path $PSScriptRoot "bootstrap.sql"

function Wait-TrinoReady {
    param([int]$MaxAttempts = 30)

    Write-Host "Esperando a que Trino esté disponible..." -ForegroundColor Cyan
    for ($i = 1; $i -le $MaxAttempts; $i++) {
        try {
            $response = Invoke-WebRequest -Uri "http://localhost:8080/v1/info" -UseBasicParsing -TimeoutSec 5
            if ($response.StatusCode -eq 200) {
                Write-Host "Trino listo." -ForegroundColor Green
                return
            }
        } catch {
            Start-Sleep -Seconds 5
        }
    }
    throw "Trino no respondió tras $MaxAttempts intentos. Verifica: docker compose ps"
}

function Invoke-BootstrapSql {
    Write-Host "Ejecutando bootstrap SQL..." -ForegroundColor Cyan

    $trinoRunning = docker ps --filter "name=trino" --format "{{.Names}}" 2>$null
    if (-not $trinoRunning) {
        throw "El contenedor 'trino' no está en ejecución. Ejecuta: docker compose up -d"
    }

    Get-Content $SqlFile -Raw | docker exec -i trino trino --server http://localhost:8080 --catalog minio
    if ($LASTEXITCODE -ne 0) {
        throw "Error al ejecutar bootstrap.sql"
    }
    Write-Host "Bootstrap SQL completado." -ForegroundColor Green
}

function Invoke-VentasDbt {
    $ventasDir = Join-Path $RootDir "domains\ventas\dbt"
    if (-not (Get-Command dbt -ErrorAction SilentlyContinue)) {
        Write-Host "dbt no encontrado. Instala con: pip install dbt-trino" -ForegroundColor Yellow
        return
    }

    Write-Host "Ejecutando modelos dbt del dominio Ventas..." -ForegroundColor Cyan
    $env:DBT_PROFILES_DIR = $ventasDir
    Push-Location $ventasDir
    try {
        dbt debug
        dbt run
        dbt test
    } finally {
        Pop-Location
    }
    Write-Host "Pipeline dbt Ventas completado." -ForegroundColor Green
}

Wait-TrinoReady
Invoke-BootstrapSql

if (-not $SkipDbt) {
    Invoke-VentasDbt
}

Write-Host ""
Write-Host "Entorno listo. Consultas de ejemplo:" -ForegroundColor Green
Write-Host "  SELECT * FROM minio.domain_ventas.raw_pedidos LIMIT 5;"
Write-Host "  SELECT * FROM minio.domain_ventas_staging.stg_pedidos LIMIT 5;"
Write-Host "  SELECT * FROM minio.domain_ventas_marts.fct_ventas_diarias;"
