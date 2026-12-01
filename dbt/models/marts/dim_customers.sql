-- Customer dimension: one row per customer_unique_id (the real person).
-- Olist issues a new customer_id per order, so customer_id is NOT the person.
-- Address is taken from the person's most recent order (SCD Type 1).

with customers as (

    select * from {{ ref('stg_olist__customers') }}

),

orders as (

    select order_id, customer_id, purchased_at from {{ ref('stg_olist__orders') }}

),

customer_orders as (

    -- Attach purchase time to each customer_id (one order per customer_id)
    select
        c.customer_unique_id,
        c.customer_id,
        c.zip_code_prefix,
        c.city,
        c.state,
        o.order_id,
        o.purchased_at
    from customers c
    left join orders o
        on c.customer_id = o.customer_id

),

latest_address as (

    -- Keep the address from the most recent order; customer_id breaks ties
    select
        customer_unique_id,
        zip_code_prefix,
        city,
        state
    from customer_orders
    qualify row_number() over (
        partition by customer_unique_id
        order by purchased_at desc nulls last, customer_id
    ) = 1

),

order_stats as (

    select
        customer_unique_id,
        min(purchased_at) as first_order_at,
        max(purchased_at) as last_order_at,
        -- count(order_id) skips nulls, so a customer with no matched order gets 0, not 1
        count(order_id)   as order_count
    from customer_orders
    group by customer_unique_id

)

select
    a.customer_unique_id,   -- primary key
    a.zip_code_prefix,
    a.city,
    a.state,
    s.first_order_at,
    s.last_order_at,
    s.order_count,
    s.order_count > 1 as is_repeat_customer
from latest_address a
join order_stats s
    on a.customer_unique_id = s.customer_unique_id
