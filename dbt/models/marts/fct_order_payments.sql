-- Order payments fact: one row per payment (order_id, payment_sequential).
-- Separate from fct_order_items because the grain differs; joining them
-- would double count payment_value.
-- Foreign keys: customer_unique_id -> dim_customers, purchase_date -> dim_date.

with payments as (

    select * from {{ ref('stg_olist__order_payments') }}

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
    p.order_id,
    p.payment_sequential,

    -- Foreign keys
    c.customer_unique_id,
    cast(o.purchased_at as date)    as purchase_date,

    -- Degenerate dimensions
    p.payment_type,
    p.payment_installments,         -- attribute, not additive
    o.status                        as order_status,
    o.purchased_at,

    -- Measure
    p.payment_value

-- Left joins so unmatched rows surface as null FKs (caught by tests) instead of vanishing
from payments p
left join orders o
    on p.order_id = o.order_id
left join customers c
    on o.customer_id = c.customer_id
