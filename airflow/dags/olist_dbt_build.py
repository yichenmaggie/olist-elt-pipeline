"""Daily Olist pipeline: install dbt packages, then build and test all models."""

from datetime import timedelta

import pendulum
from airflow.providers.standard.operators.bash import BashOperator
from airflow.sdk import DAG

# dbt lives in its own venv inside the image; the project is mounted from the repo.
DBT_BIN = "/usr/local/airflow/dbt_venv/bin/dbt"
DBT_PROJECT_DIR = "/usr/local/airflow/dbt"

default_args = {
    "owner": "maggie",
    # One retry covers transient errors (e.g. timeouts); failing tests won't pass on retry.
    "retries": 1,
    "retry_delay": timedelta(minutes=5),
}

with DAG(
    dag_id="olist_dbt_build",
    description="Build and test the Olist dbt project (staging + marts).",
    schedule="0 6 * * *",
    start_date=pendulum.datetime(2026, 12, 1, tz="Asia/Taipei"),
    catchup=False,
    max_active_runs=1,  # avoid two runs rebuilding the same tables at once
    default_args=default_args,
    tags=["olist", "dbt"],
) as dag:

    # Install packages from packages.yml (dbt_utils) before building.
    dbt_deps = BashOperator(
        task_id="dbt_deps",
        bash_command=f"{DBT_BIN} deps --project-dir {DBT_PROJECT_DIR}",
    )

    # Build models and run tests in dependency order; failed tests skip downstream models.
    dbt_build = BashOperator(
        task_id="dbt_build",
        bash_command=f"{DBT_BIN} build --project-dir {DBT_PROJECT_DIR}",
    )

    dbt_deps >> dbt_build
