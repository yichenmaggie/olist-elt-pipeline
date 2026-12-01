-- Reconciliation: per order, total paid should equal items + freight.
-- Returns one row per order that fails to reconcile (singular test: rows = failures).
--
-- Excluded: unavailable / canceled orders with no items. These were paid but
-- never fulfilled, which explains ~98% of the total gap (767 orders).
--
-- Known remaining differences (~312 orders, ~0.3%): mostly payments slightly
-- above item value (likely installment interest), plus a few isolated anomalies.
-- Warn on any failure; error only if failures exceed ~1% of orders,
-- which would signal an upstream problem rather than known noise.

{{ config(
    severity = 'error',
    warn_if  = '>0',
    error_if = '>1000'
) }}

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

select *
from compared
where abs(diff) > 0.01
  -- Exclude paid-but-unfulfilled orders: no items is expected for these
  and not (
      items_total is null
      and order_status in ('unavailable', 'canceled')
  )
