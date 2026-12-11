-- Lists every order whose payments don't match items + freight,
-- excluding paid-but-unfulfilled orders (no items is expected there).
-- Warn only: these are known small differences, kept for investigation.
-- store_failures saves the rows as a table so they can be queried later.
-- Stored in STAGING because the dbt role cannot create new schemas.

{{ config(
    severity = 'warn',
    store_failures = true,
    schema = 'staging'
) }}

select
    order_id,
    order_status,
    items_total,
    paid_total,
    diff,
    reconciliation_status
from {{ ref('int_order_reconciliation') }}
where reconciliation_status != 'matched'
  and not is_expected_gap
