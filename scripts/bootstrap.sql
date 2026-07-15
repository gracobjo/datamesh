-- =============================================================================
-- Bootstrap — Esquemas y tablas de prueba del Data Mesh
-- =============================================================================
-- Pilar Data Mesh: Data as a Product — cada dominio publica datasets crudos
-- en su bucket S3 dedicado, registrados en el metastore para consumo federado.
--
-- Ejecutar tras `docker compose up -d` cuando Trino esté disponible.
-- Idempotente: recrea tablas crudas en cada ejecución (DROP + CTAS).
-- =============================================================================

-- ---------------------------------------------------------------------------
-- Dominio: Ventas
-- ---------------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS minio.domain_ventas
WITH (location = 's3a://domain-ventas/');

DROP TABLE IF EXISTS minio.domain_ventas.raw_pedidos;

CREATE TABLE minio.domain_ventas.raw_pedidos
WITH (
    format = 'PARQUET',
    external_location = 's3a://domain-ventas/raw/pedidos/'
)
AS
SELECT *
FROM (
    VALUES
        (BIGINT '1', BIGINT '101', VARCHAR 'Laptop Pro',       INTEGER '2', DOUBLE '1299.99', DATE '2024-01-15'),
        (BIGINT '2', BIGINT '102', VARCHAR 'Monitor 27"',      INTEGER '1', DOUBLE  '449.50', DATE '2024-01-15'),
        (BIGINT '3', BIGINT '101', VARCHAR 'Teclado Mecánico', INTEGER '3', DOUBLE   '89.99', DATE '2024-01-16'),
        (BIGINT '4', BIGINT '103', VARCHAR 'Laptop Pro',       INTEGER '1', DOUBLE '1299.99', DATE '2024-01-16'),
        (BIGINT '5', BIGINT '104', VARCHAR 'Webcam HD',        INTEGER '2', DOUBLE   '79.00', DATE '2024-01-17'),
        (BIGINT '6', BIGINT '102', VARCHAR 'Auriculares BT',   INTEGER '1', DOUBLE  '199.00', DATE '2024-01-17'),
        (BIGINT '7', BIGINT '105', VARCHAR 'Monitor 27"',      INTEGER '2', DOUBLE  '449.50', DATE '2024-01-18'),
        (BIGINT '8', BIGINT '103', VARCHAR 'Dock USB-C',       INTEGER '1', DOUBLE  '129.00', DATE '2024-01-18')
) AS t(pedido_id, cliente_id, producto, cantidad, precio_unitario, fecha_pedido);

-- ---------------------------------------------------------------------------
-- Dominio: Clientes (referencia cruzada inter-dominio)
-- ---------------------------------------------------------------------------
CREATE SCHEMA IF NOT EXISTS minio.domain_clientes
WITH (location = 's3a://domain-clientes/');

DROP TABLE IF EXISTS minio.domain_clientes.raw_clientes;

CREATE TABLE minio.domain_clientes.raw_clientes
WITH (
    format = 'PARQUET',
    external_location = 's3a://domain-clientes/raw/clientes/'
)
AS
SELECT *
FROM (
    VALUES
        (BIGINT '101', VARCHAR 'Acme Corp',        VARCHAR 'Enterprise', VARCHAR 'ES'),
        (BIGINT '102', VARCHAR 'Globex SA',        VARCHAR 'Mid-Market', VARCHAR 'MX'),
        (BIGINT '103', VARCHAR 'Initech',          VARCHAR 'Enterprise', VARCHAR 'US'),
        (BIGINT '104', VARCHAR 'Umbrella LLC',     VARCHAR 'SMB',        VARCHAR 'UK'),
        (BIGINT '105', VARCHAR 'Stark Industries', VARCHAR 'Enterprise', VARCHAR 'US')
) AS t(cliente_id, nombre, segmento, pais);

-- ---------------------------------------------------------------------------
-- Verificación
-- ---------------------------------------------------------------------------
SELECT 'domain_ventas.raw_pedidos' AS tabla, count(*) AS filas
FROM minio.domain_ventas.raw_pedidos
UNION ALL
SELECT 'domain_clientes.raw_clientes', count(*)
FROM minio.domain_clientes.raw_clientes;
