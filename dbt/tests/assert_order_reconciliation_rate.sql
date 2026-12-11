-- Fails the build when unexpected mismatches exceed 1% of all orders.
-- A ratio (not a fixed row count) keeps the threshold meaningful as data grows.
-- Returns one row only when the threshold is breached.

{{ config(severity = 'error') }}

with stats as (

    select
        count(*) as total_orders,
        count_if(reconciliation_status != 'matched' and not is_expected_gap)
            as unexpected_mismatches
    from {{ ref('int_order_reconciliation') }}

)

select
    total_orders,
    unexpected_mismatches,
    unexpected_mismatches / total_orders as mismatch_rate
from stats
where unexpected_mismatches / total_orders > 0.01
