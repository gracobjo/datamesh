{{
    config(
        materialized='view',
        tags=['ventas', 'staging']
    )
}}

-- Capa staging: limpieza y enriquecimiento básico del dominio Ventas
select
    pedido_id,
    cliente_id,
    trim(producto) as producto,
    cantidad,
    precio_unitario,
    cast(cantidad as double) * precio_unitario as importe_total,
    fecha_pedido
from {{ source('ventas_raw', 'raw_pedidos') }}
where cantidad > 0
  and precio_unitario >= 0
