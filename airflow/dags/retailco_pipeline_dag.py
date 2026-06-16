"""
RetailCo End-to-End Pipeline DAG
Uses DockerOperator for extract and load tasks so Airflow
stays as a pure orchestrator — heavy work runs in separate containers.
Task order: extract → load → dbt_snapshot → dbt_staging → dbt_marts → dbt_test
"""
from datetime import datetime, timedelta
from airflow import DAG
from airflow.providers.docker.operators.docker import DockerOperator
from airflow.operators.bash import BashOperator
from docker.types import Mount

DBT_DIR = '/opt/airflow/dbt_retailco'

default_args = {
    'owner': 'retailco-team',
    'depends_on_past': False,
    'retries': 2,
    'retry_delay': timedelta(minutes=5),
    'retry_exponential_backoff': True,
    'max_retry_delay': timedelta(minutes=30),
    'email_on_failure': False,
}

with DAG(
    dag_id='retailco_pipeline',
    default_args=default_args,
    description='RetailCo full pipeline: ERP → Lake → Warehouse → dbt',
    schedule_interval='@daily',
    start_date=datetime(2024, 1, 1),
    catchup=False,
    max_active_runs=1,
    tags=['retailco', 'stage8'],
) as dag:

    # DockerOperator spins up a fresh container just for extraction
    # Airflow is just the orchestrator — it doesn't do the heavy work
    extract = DockerOperator(
        task_id='extract_from_erp',
        image='retailco-extractor:latest',
        command='python erp_extractor.py',
        network_mode='retailco-pipeline_default',
        auto_remove='success',
        environment={
            'ERP_API_KEY': '{{ var.value.erp_api_key }}',
            'LAKE_HOST': 'lake_db',
            'LAKE_PORT': '5432',
            'LAKE_DB': 'lake',
            'LAKE_USER': 'lake_user',
            'LAKE_PASSWORD': 'lake_pass',
        },
        mount_tmp_dir=False,
    )

    # DockerOperator spins up a fresh container just for dlt loading
    load = DockerOperator(
        task_id='load_lake_to_warehouse',
        image='retailco-dlt:latest',
        command='python lake_to_warehouse.py',
        network_mode='retailco-pipeline_default',
        auto_remove='success',
        environment={
            'LAKE_HOST': 'lake_db',
            'LAKE_PORT': '5432',
            'LAKE_DB': 'lake',
            'LAKE_USER': 'lake_user',
            'LAKE_PASSWORD': 'lake_pass',
            'WH_HOST': 'warehouse_db',
            'WH_PORT': '5432',
            'WH_DB': 'warehouse',
            'WH_USER': 'wh_user',
            'WH_PASSWORD': 'wh_pass',
        },
        mount_tmp_dir=False,
    )

    # dbt runs inside the Airflow container via BashOperator
    # This is fine because dbt is lightweight and stateless
    dbt_snapshot = BashOperator(
        task_id='dbt_snapshot',
        bash_command=f'cd {DBT_DIR} && dbt snapshot --profiles-dir .',
    )

    dbt_staging = BashOperator(
        task_id='dbt_run_staging',
        bash_command=f'cd {DBT_DIR} && dbt run --select staging --profiles-dir .',
    )

    dbt_marts = BashOperator(
        task_id='dbt_run_marts',
        bash_command=f'cd {DBT_DIR} && dbt run --select marts --profiles-dir .',
    )

    dbt_test = BashOperator(
        task_id='dbt_test',
        bash_command=f'cd {DBT_DIR} && dbt test --profiles-dir .',
    )

    # Strict linear dependency
    extract >> load >> dbt_snapshot >> dbt_staging >> dbt_marts >> dbt_test