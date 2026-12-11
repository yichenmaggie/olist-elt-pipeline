FROM astrocrpublic.azurecr.io/runtime:3.4-1

# Install dbt in an isolated venv to avoid dependency conflicts with Airflow.
# dbt versions match the local dev environment (Python version differs).
RUN python -m venv dbt_venv && \
    dbt_venv/bin/pip install --no-cache-dir \
        dbt-core==1.12.6 \
        dbt-snowflake==1.12.4

# dbt project and profile are mounted from the repo (see docker-compose.override.yml).
ENV DBT_PROFILES_DIR=/usr/local/airflow/dbt/profiles

# Keep dbt's runtime output inside the container so it never writes into the
# mounted repo folder, which the local dbt also uses.
ENV DBT_TARGET_PATH=/tmp/dbt_target \
    DBT_LOG_PATH=/tmp/dbt_logs \
    DBT_PACKAGES_DIR=/tmp/dbt_packages
