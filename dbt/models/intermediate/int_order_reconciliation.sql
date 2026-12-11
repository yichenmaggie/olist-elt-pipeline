-- Order-level reconciliation: one row per order, comparing total paid
-- against items + freight. Shared by the reconciliation tests.

with items as (

    select order_id, sum(item_total_value) as items_total
    from {{ ref('fct_order_items') }}
    group by order_id

),

payments as (

    select
        order_id,
        max(order_status)  as order_status,
        sum(payment_value) as paid_total
    from {{ ref('fct_order_payments') }}
    group by order_id

),

compared as (

    select
        coalesce(i.order_id, p.order_id) as order_id,
        p.order_status,
        i.items_total,
        p.paid_total,
        coalesce(p.paid_total, 0) - coalesce(i.items_total, 0) as diff
    from items i
    full outer join payments p
        on i.order_id = p.order_id

)

select
    order_id,
    order_status,
    items_total,
    paid_total,
    diff,
    case
        when items_total is null then 'payments_only'
        when paid_total is null  then 'items_only'
        when abs(diff) <= 0.01   then 'matched'
        when diff > 0            then 'paid_more'
        else 'paid_less'
    end as reconciliation_status,
    -- Paid but never fulfilled: no items is expected, not a data problem
    (items_total is null and order_status in ('unavailable', 'canceled')) as is_expected_gap
from compared
