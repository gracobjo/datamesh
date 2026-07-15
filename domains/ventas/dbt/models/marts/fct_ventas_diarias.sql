{{
    config(
        materialized='table',
        tags=['ventas', 'marts', 'data_product']
    )
}}

-- Producto de datos: ventas diarias listas para consumo inter-dominio
select
    fecha_pedido,
    count(distinct pedido_id) as num_pedidos,
    count(distinct cliente_id) as num_clientes,
    sum(cantidad) as unidades_vendidas,
    round(sum(importe_total), 2) as ventas_totales,
    round(avg(importe_total), 2) as ticket_medio
from {{ ref('stg_pedidos') }}
group by fecha_pedido
order by fecha_pedido
