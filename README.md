# Olist ELT Pipeline

A batch ELT pipeline on the Olist Brazilian e-commerce dataset. Raw CSVs are loaded into **Snowflake**, transformed into a star schema with **dbt**, and run daily by **Airflow** in Docker. The project focuses on clear table grain, automated tests, and an order-level reconciliation between what customers paid and what they ordered.

![dbt lineage](docs/evidence/dbt_lineage.png)

## Tech stack

Snowflake · dbt Core 1.12 (dbt-snowflake, dbt_utils) · Airflow 3 (Astro CLI, Docker) · Python 3.12

## Architecture

```mermaid
flowchart LR
  csv["Olist CSVs"] -->|"upload to stage"| stage["Snowflake stage"]
  stage -->|"COPY INTO (load_raw.sql)"| raw[("RAW")]
  raw --> stg["dbt staging<br/>4 views"]
  stg --> marts["dbt marts<br/>2 facts, 2 dims"]
  marts --> int["int_order_reconciliation"]
  int --> recon["reconciliation tests"]
  airflow["Airflow DAG<br/>daily 06:00 Taipei"] -->|"dbt deps → dbt build"| stg
```

- **RAW** keeps source values as-is (timestamps stay strings).
- **STAGING** is a 1:1 view per source table: renaming, type casting, no business logic.
- **MARTS** holds the star schema as physical tables.
- Loading is run manually with `snowflake/load_raw.sql`; the Airflow DAG runs `dbt deps` then `dbt build`.

## Data model

| Model | Type | Grain | Rows |
|---|---|---|---|
| `fct_order_items` | fact | one row per item in an order (`order_id`, `order_item_id`) | 112,650 |
| `fct_order_payments` | fact | one row per payment (`order_id`, `payment_sequential`) | 103,886 |
| `dim_customers` | dimension | one row per person (`customer_unique_id`) | 96,096 |
| `dim_date` | dimension | one row per day, 2016-01-01 to 2018-12-31 | 1,096 |

Key design decisions:

- **Payments are a separate fact.** An order can have several items and several payments; joining them in one table would multiply rows. Each fact keeps its own grain.
- **Customers are keyed by `customer_unique_id`.** Olist issues a new `customer_id` for every order, so `customer_id` does not identify a person. 96,096 people placed 99,441 orders; 2,997 are repeat customers.
- **Address is taken from the latest order (SCD Type 1).** 252 of the 2,997 repeat customers (8.4%) ordered from more than one address; without this rule they would produce duplicate rows.
- **Facts use left joins.** An unmatched key surfaces as a null foreign key that a test catches, instead of a row silently disappearing.
- **Facts keep every order status**, including canceled and unavailable orders, because reconciliation and cancellation analysis need them. Revenue metrics should filter by status (see Roadmap).

## Data quality

`dbt build` runs **34 tests** alongside the models:

- Primary keys: `unique` + `not_null`, and `dbt_utils.unique_combination_of_columns` for composite keys
- Foreign keys: `relationships` tests from each fact to both dimensions
- Value checks: `accepted_values` for order status and payment type, `accepted_range` for amounts
- Two singular tests for payment reconciliation (below)

### Payment reconciliation

For each order, total paid should equal item price plus freight. Across the dataset, payments are 16,008,872.12 BRL and items plus freight are 15,843,553.24 BRL, a gap of 165,318.88. The comparison is done at order level in `int_order_reconciliation`, which explains the whole gap:

| Category | Orders | Total difference (BRL) |
|---|---:|---:|
| Matched (within 0.01) | 98,362 | 0.00 |
| Paid, but canceled/unavailable with no items (expected) | 767 | ≈ 161,676 |
| Paid more than items + freight | 264 | +3,070.14 |
| Paid less than items + freight | 39 | −199.08 |
| Payments with no items, other statuses | 8 | +915.06 |
| Items with no payment | 1 | −143.46 |

The 312 unexpected mismatches (0.31% of orders) are handled by two tests:

- `assert_order_reconciliation_rows` lists every mismatched order as a **warning** and stores them in a table (`store_failures`) so they can be queried, without stopping the pipeline.
- `assert_order_reconciliation_rate` **fails the build** if mismatches exceed 1% of orders. A ratio keeps the threshold meaningful as data grows, unlike a fixed row count.

Overpaid orders are strongly associated with installments: 94% of them were paid in installments (average 6.3) versus 51% of matched orders (average 2.9). This is consistent with installment interest, though the dataset has no interest field to confirm it. Underpaid orders look like matched orders on installments, so their cause is unexplained.

## Results

A full run passes with two known warnings: the reconciliation rows test above, and one undocumented `payment_type` value (`not_defined`, 3 payments).

```
Done. PASS=41 WARN=2 ERROR=0 SKIP=0 NO-OP=0 REUSED=0 TOTAL=43
```

Full output: [`docs/evidence/dbt_build_output.txt`](docs/evidence/dbt_build_output.txt)

Airflow runs, including two deliberately broken runs used to capture failure logs:

![Airflow grid](docs/evidence/airflow_grid.png)

![Airflow graph](docs/evidence/airflow_graph.png)

**dbt docs:** [`docs/dbt-docs/index.html`](docs/dbt-docs/index.html) is a self-contained static site with the Snowflake catalog. Download it and open it in a browser.

## Failure logs

[`failure_logs/`](failure_logs/) contains logs from deliberately broken runs, plus one healthy run as a control. They are test data for a planned pipeline-diagnosis agent. Snowflake account details are replaced with placeholders by [`scripts/mask_logs.py`](scripts/mask_logs.py); unmasked logs never leave `failure_logs/raw/`, which is gitignored.

| Case | Failure | Layer |
|---|---|---|
| `00_healthy` | none (two known warnings) | — |
| `a_invalid_column` | column name typo, rejected by Snowflake | code (run time) |
| `b_missing_ref` | `ref()` to a model that doesn't exist | code (parse time) |
| `c_reconciliation_threshold` | mismatch rate above the threshold | data quality |
| `d_bad_password` | wrong password | connection |
| `f_duplicate_primary_key` | dedup step removed, `unique` test fails | code (logic) |
| `g_insufficient_privileges` | role without create privileges | permissions |

## Repository structure

```
airflow/          Astro project: Dockerfile, DAG, compose override
dbt/
  models/
    staging/      1:1 views over RAW
    intermediate/ reusable logic (order reconciliation)
    marts/        facts and dimensions
  tests/          singular tests
  profiles/       the single dbt profile (reads credentials from env vars)
docs/
  evidence/       build output and screenshots
  dbt-docs/       static dbt docs site
failure_logs/     masked logs from broken runs
scripts/          log masking
snowflake/        setup, role and load scripts
```

## How to run

Requirements: a Snowflake account, Python 3.12, Docker, and the [Astro CLI](https://www.astronomer.io/docs/astro/cli/install-cli).

**1. Snowflake**

1. Run `snowflake/setup.sql` (warehouse, database, schemas) and `snowflake/roles.sql` (a least-privilege role for dbt).
2. Download the [Olist dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce). Run Section 1 of `snowflake/load_raw.sql`, upload the four CSVs (customers, orders, order items, order payments) to the `olist_stage` stage, then run Section 2.

**2. Credentials**

```bash
cp .env.example .env               # fill in account, user, password; SNOWFLAKE_ROLE=OLIST_DBT_ROLE
ln -s ../.env airflow/.env         # Airflow reads the same file
```

**3. dbt (local)**

```bash
python3.12 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
set -a; source .env; set +a
export DBT_PROFILES_DIR="$PWD/dbt/profiles"
cd dbt && dbt deps && dbt build
```

**4. Airflow**

```bash
cd airflow && astro dev start
```

Open the UI at the URL the CLI prints, then unpause and trigger `olist_dbt_build`. The container mounts `dbt/` from the repo and writes dbt's target, logs and packages to `/tmp` inside the container, so local and container runs don't interfere.

## Known limitations

- **Static data.** The Olist dataset doesn't change, so each daily run rebuilds the same result. Marts are full-refresh tables, which makes reruns idempotent.
- **Loading is outside the DAG.** CSVs are uploaded and loaded manually; Airflow orchestrates dbt only.
- **One environment.** Local and Airflow runs write to the same schemas; there is no separate dev and prod.
- **Password authentication.** Fine for a trial account; production would use key-pair authentication.

## Roadmap

- CI with GitHub Actions: `dbt parse` and DAG tests, without a Snowflake connection
- DAG tests to replace the Astro template test
- More failure cases (missing packages, package download failure, DAG import errors) and a labelled root cause for each case
- An `is_fulfilled` flag and column descriptions to define revenue metrics
- SCD Type 2 snapshot for customer addresses
- An AI extension: LLM classification of customer reviews and a diagnosis agent over the failure logs
