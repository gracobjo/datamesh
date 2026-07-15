# Manual de Usuario

Guía para analistas y consumidores de datos que utilizan el entorno Data Mesh local para consultar productos de datos, explorar el lakehouse y verificar pipelines de transformación.

---

## 1. Introducción

Este entorno simula una arquitectura **Data Mesh** donde cada dominio de negocio (Ventas, Clientes, etc.) publica sus propios productos de datos en un almacenamiento compartido (MinIO), accesibles mediante consultas SQL federadas (Trino).

**Qué puedes hacer como usuario:**

- Consultar tablas crudas y transformadas con SQL
- Explorar buckets y archivos en la consola MinIO
- Monitorizar consultas en la interfaz web de Trino
- Ejecutar el bootstrap para cargar datos de demostración
- Visualizar métricas de ventas generadas por dbt

---

## 2. Requisitos previos

| Requisito | Versión mínima | Verificación |
|-----------|----------------|--------------|
| Docker Desktop | 4.x | `docker --version` |
| Docker Compose | v2 | `docker compose version` |
| Python (opcional, para dbt) | 3.10+ | `python --version` |
| Memoria RAM | 8 GB recomendados | — |
| Puertos libres | 8080, 9000, 9001, 5432, 9083 | — |

---

## 3. Instalación y arranque

### 3.1 Clonar el repositorio

```powershell
git clone https://github.com/gracobjo/datamesh.git
cd datamesh
```

### 3.2 Preparar imagen Hive Metastore

La imagen `bitsondatathings/hive-metastore` es un alias local de la imagen comunitaria. Ejecuta **una sola vez**:

```powershell
docker pull bitsondatadev/hive-metastore:latest
docker tag bitsondatadev/hive-metastore:latest bitsondatathings/hive-metastore:latest
```

### 3.3 Levantar la plataforma

```powershell
docker compose up -d
```

Espera 1–2 minutos hasta que todos los servicios estén activos:

```powershell
docker compose ps
```

Estado esperado: `minio`, `metastore-db`, `hive-metastore` y `trino` en **running**; `minio-init` en **exited (0)**.

### 3.4 Cargar datos de demostración

**Windows (PowerShell):**

```powershell
pip install -r requirements.txt
.\scripts\bootstrap.ps1
```

**Linux / macOS:**

```bash
pip install -r requirements.txt
chmod +x scripts/bootstrap.sh
./scripts/bootstrap.sh
```

**Solo datos, sin dbt:**

```powershell
.\scripts\bootstrap.ps1 -SkipDbt
```

---

## 4. Interfaces web

### 4.1 Trino — Motor de consultas SQL

| Campo | Valor |
|-------|-------|
| URL | http://localhost:8080 |
| Autenticación | Ninguna (entorno local) |

**Uso:**

1. Abre la URL en el navegador
2. Pulsa **Run** o usa el CLI (ver sección 5)
3. Revisa el historial de consultas y tiempos de ejecución en el panel

### 4.2 MinIO — Consola de almacenamiento

| Campo | Valor |
|-------|-------|
| URL | http://localhost:9001 |
| Usuario | `minioadmin` |
| Contraseña | `minioadmin` |

**Buckets disponibles tras el bootstrap:**

| Bucket | Dominio | Contenido |
|--------|---------|-----------|
| `warehouse` | Plataforma | Warehouse por defecto del metastore |
| `domain-ventas` | Ventas | Pedidos crudos y tablas transformadas |
| `domain-clientes` | Clientes | Datos maestros de clientes |

**Navegación:** Object Browser → selecciona bucket → explora carpetas `raw/`, etc.

---

## 5. Consultas SQL

### 5.1 Acceso desde línea de comandos

```powershell
docker exec -it trino trino --server http://localhost:8080 --catalog minio
```

### 5.2 Explorar catálogo

```sql
-- Listar esquemas (dominios)
SHOW SCHEMAS FROM minio;

-- Listar tablas del dominio Ventas
SHOW TABLES FROM minio.domain_ventas;
SHOW TABLES FROM minio.domain_ventas_staging;
SHOW TABLES FROM minio.domain_ventas_marts;
```

### 5.3 Consultas de ejemplo

**Pedidos crudos (capa raw):**

```sql
SELECT *
FROM minio.domain_ventas.raw_pedidos
ORDER BY fecha_pedido;
```

**Pedidos estandarizados (capa staging — generada por dbt):**

```sql
SELECT
    pedido_id,
    cliente_id,
    producto,
    importe_total,
    fecha_pedido
FROM minio.domain_ventas_staging.stg_pedidos;
```

**Producto de datos: ventas diarias (capa marts):**

```sql
SELECT
    fecha_pedido,
    num_pedidos,
    num_clientes,
    unidades_vendidas,
    ventas_totales,
    ticket_medio
FROM minio.domain_ventas_marts.fct_ventas_diarias
ORDER BY fecha_pedido;
```

**Clientes del dominio Clientes:**

```sql
SELECT *
FROM minio.domain_clientes.raw_clientes
ORDER BY cliente_id;
```

**Consulta inter-dominio (join manual):**

```sql
SELECT
    p.pedido_id,
    p.producto,
    p.fecha_pedido,
    c.nombre   AS cliente,
    c.segmento,
    c.pais
FROM minio.domain_ventas.raw_pedidos p
JOIN minio.domain_clientes.raw_clientes c
  ON p.cliente_id = c.cliente_id;
```

---

## 6. Convención de nombres

El catálogo Trino sigue el patrón **`minio.<esquema>.<tabla>`**:

| Esquema | Significado |
|---------|-------------|
| `domain_ventas` | Datos crudos del dominio Ventas |
| `domain_ventas_staging` | Capa de limpieza (dbt) |
| `domain_ventas_marts` | Productos de datos finales (dbt) |
| `domain_clientes` | Datos crudos del dominio Clientes |

---

## 7. Operaciones habituales

### 7.1 Reiniciar la plataforma

```powershell
docker compose restart
```

### 7.2 Detener la plataforma

```powershell
docker compose down
```

Los datos persisten en `./data/minio` y `./data/postgres`.

### 7.3 Eliminar todos los datos y empezar de cero

```powershell
docker compose down
Remove-Item -Recurse -Force .\data\minio, .\data\postgres
docker compose up -d
.\scripts\bootstrap.ps1
```

### 7.4 Recargar solo datos de prueba

```powershell
.\scripts\bootstrap.ps1 -SkipDbt
```

El script es **idempotente**: recrea las tablas crudas en cada ejecución.

### 7.5 Ver logs de un servicio

```powershell
docker compose logs -f trino
docker compose logs -f hive-metastore
```

---

## 8. Solución de problemas

| Síntoma | Causa probable | Solución |
|---------|------------------|----------|
| `trino` no arranca | Metastore no listo | `docker compose logs hive-metastore` — espera y reinicia |
| `trino` sale con error de `node.environment` | Valor con guiones (p. ej. `datamesh-local`) | Usa solo `[a-z0-9_]` en `trino-config/node.properties` |
| `trino` falla con `hive.s3.* was not used` | Config legacy incompatible con Trino 482+ | Usa `fs.s3.enabled` y propiedades `s3.*` (ver Manual de Desarrollador §4.1) |
| Error al pull de `bitsondatathings/hive-metastore` | Imagen no existe en Docker Hub | Ejecuta el `docker tag` de la sección 3.2 |
| `Bind for 0.0.0.0:9000/8080 failed` | Otro contenedor usa el puerto | `docker stop namenode` (u otro) o cambia el puerto en `docker-compose.yml` |
| Docker API / `dockerDesktopLinuxEngine` | Docker Desktop apagado | Abre Docker Desktop y espera a que el daemon esté listo |
| Bootstrap timeout | Trino aún iniciando | Espera 2 min; verifica http://localhost:8080/v1/info |
| Tabla no encontrada | Bootstrap no ejecutado | Ejecuta `.\scripts\bootstrap.ps1` |
| Puerto 8080 en uso | Conflicto con otra app | Cambia el puerto en `docker-compose.yml` |
| `dbt: command not found` | Python/dbt no instalado | `pip install -r requirements.txt` |
| Esquema `_staging` vacío | dbt no ejecutado | Ejecuta bootstrap sin `-SkipDbt` o `dbt run` manualmente |

### Verificar salud de Trino

```powershell
Invoke-WebRequest -Uri "http://localhost:8080/v1/info" -UseBasicParsing
```

Respuesta esperada: HTTP 200 con JSON de información del cluster.

---

## 9. Datos de demostración incluidos

### Dominio Ventas — `raw_pedidos` (8 filas)

| pedido_id | cliente_id | producto | cantidad | precio_unitario | fecha |
|-----------|------------|----------|----------|-----------------|-------|
| 1 | 101 | Laptop Pro | 2 | 1299.99 | 2024-01-15 |
| 2 | 102 | Monitor 27" | 1 | 449.50 | 2024-01-15 |
| … | … | … | … | … | … |

### Dominio Clientes — `raw_clientes` (5 filas)

| cliente_id | nombre | segmento | pais |
|------------|--------|----------|------|
| 101 | Acme Corp | Enterprise | ES |
| 102 | Globex SA | Mid-Market | MX |
| … | … | … | … |

### Producto de datos — `fct_ventas_diarias`

Agregación por día con: número de pedidos, clientes únicos, unidades vendidas, ventas totales y ticket medio.

---

## 10. Glosario

| Término | Definición |
|---------|------------|
| **Data Mesh** | Paradigma de arquitectura de datos donde cada dominio es dueño de sus productos de datos |
| **Producto de datos** | Dataset documentado, versionado y listo para consumo (ej. `fct_ventas_diarias`) |
| **Catálogo** | En Trino, equivalente a una base de datos (`minio`) |
| **Esquema** | Agrupación lógica de tablas por dominio o capa |
| **dbt** | Herramienta para transformar datos con SQL versionado |
| **Lakehouse** | Almacenamiento de objetos (MinIO) + metadatos estructurados (Hive Metastore) |

---

## 11. Referencias

- [Manual de Desarrollador](MANUAL_DESARROLLADOR.md) — extender dominios, configurar dbt, arquitectura
- [Repositorio GitHub](https://github.com/gracobjo/datamesh)
- [Documentación Trino](https://trino.io/docs/current/)
- [Documentación MinIO](https://min.io/docs/minio/linux/index.html)
- [Documentación dbt](https://docs.getdbt.com/)
