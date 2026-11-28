import pendulum
from airflow.sdk import dag, task

PROJECT_DIR = "/opt/airflow/project"
DBT_PROJECT = "/opt/airflow/project/dbt"

@dag(
    dag_id="olist_pipeline",
    description="Olist ELT data pipeline",
    start_date=pendulum.datetime(2026, 1, 1, tz="Asia/Jerusalem"),
    schedule="@daily",
    catchup=False,
)
def olist_pipeline():

    @task.bash(cwd=PROJECT_DIR)
    def upload_to_rustfs():
        return "python scripts/upload_to_s3.py"

    @task.bash(cwd=PROJECT_DIR)
    def load_bronze_to_snowflake():
        return "python scripts/load_to_snowflake.py"

    @task.bash(cwd=DBT_PROJECT)
    def test_bronze_sources():
        return f'dbt test --select "source:*"'

    @task.bash(cwd=DBT_PROJECT)
    def dbt_staging():
        return f"dbt build --select staging"
    @task.bash(cwd=DBT_PROJECT)
    def dbt_intermediate():
        return f"dbt build --select intermediate"

    @task.bash(cwd=DBT_PROJECT)
    def dbt_marts():
        return f"dbt build --select marts"

    (
        upload_to_rustfs()
        >> load_bronze_to_snowflake()
        >> test_bronze_sources()
        >> dbt_staging()
        >> dbt_intermediate()
        >> dbt_marts()
    )


olist_pipeline()