-- Order items fact: one row per item in an order (order_id, order_item_id).
-- Foreign keys: customer_unique_id -> dim_customers, purchase_date -> dim_date.
-- product_id / seller_id kept for future dim_products / dim_sellers.

with order_items as (

    select * from {{ ref('stg_olist__order_items') }}

),

orders as (

    select order_id, customer_id, status, purchased_at
    from {{ ref('stg_olist__orders') }}

),

customers as (

    select customer_id, customer_unique_id
    from {{ ref('stg_olist__customers') }}

)

select
    -- Composite primary key
    oi.order_id,
    oi.order_item_id,

    -- Foreign keys
    c.customer_unique_id,
    cast(o.purchased_at as date)    as purchase_date,
    oi.product_id,
    oi.seller_id,

    -- Degenerate dimensions (order attributes kept on the fact)
    o.status                        as order_status,
    o.purchased_at,
    oi.shipping_limit_at,

    -- Measures
    oi.price,
    oi.freight_value,
    oi.price + oi.freight_value     as item_total_value

-- Left joins so unmatched rows surface as null FKs (caught by tests) instead of vanishing
from order_items oi
left join orders o
    on oi.order_id = o.order_id
left join customers c
    on o.customer_id = c.customer_id
