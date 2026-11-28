import logging
import os
import tempfile
from pathlib import Path

import boto3
import snowflake.connector
from botocore.client import Config
from dotenv import load_dotenv


# =========================================================
# Configuration
# =========================================================

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(message)s",
)
logger = logging.getLogger(__name__)

# Assumes this script is stored one directory below the project root.
BASE_DIR = Path(__file__).resolve().parents[1]
load_dotenv(BASE_DIR / ".env")

# RustFS
RUSTFS_URL = os.getenv("RUSTFS_URL", "http://localhost:9000")
RUSTFS_ACCESS_KEY = os.getenv("RUSTFS_ACCESS_KEY")
RUSTFS_SECRET_KEY = os.getenv("RUSTFS_SECRET_KEY")
BUCKET_NAME = "olist"
RUSTFS_PREFIX = "raw/"

# Snowflake
SNOWFLAKE_ACCOUNT = os.getenv("SNOWFLAKE_ACCOUNT")
SNOWFLAKE_USER = os.getenv("SNOWFLAKE_USER")
SNOWFLAKE_PASSWORD = os.getenv("SNOWFLAKE_PASSWORD")
SNOWFLAKE_ROLE = os.getenv("SNOWFLAKE_ROLE")
SNOWFLAKE_WAREHOUSE = os.getenv("SNOWFLAKE_WAREHOUSE", "OLIST_WH")
SNOWFLAKE_DATABASE = os.getenv("SNOWFLAKE_DATABASE", "OLIST_DB")
SNOWFLAKE_SCHEMA = os.getenv("SNOWFLAKE_SCHEMA", "BRONZE")
SNOWFLAKE_STAGE = "OLIST_DB.BRONZE.OLIST_RAW_STAGE"

# Source CSV -> Bronze table
FILE_TO_TABLE = {
    "olist_customers_dataset.csv": "CUSTOMERS",
    "olist_geolocation_dataset.csv": "GEOLOCATION",
    "olist_products_dataset.csv": "PRODUCTS",
    "olist_sellers_dataset.csv": "SELLERS",
    "product_category_name_translation.csv": "CATEGORY_TRANSLATION",
    "olist_orders_dataset.csv": "ORDERS",
    "olist_order_items_dataset.csv": "ORDER_ITEMS",
    "olist_order_payments_dataset.csv": "ORDER_PAYMENTS",
    "olist_order_reviews_dataset.csv": "ORDER_REVIEWS",
}



def create_rustfs_client():
    return boto3.client(
        "s3",
        endpoint_url=RUSTFS_URL,
        aws_access_key_id=RUSTFS_ACCESS_KEY,
        aws_secret_access_key=RUSTFS_SECRET_KEY,
        config=Config(signature_version="s3v4"),
        region_name="il-central-1",
    )


def create_snowflake_connection():
    connection_options = {
        "account": SNOWFLAKE_ACCOUNT,
        "user": SNOWFLAKE_USER,
        "password": SNOWFLAKE_PASSWORD,
        "warehouse": SNOWFLAKE_WAREHOUSE,
        "database": SNOWFLAKE_DATABASE,
        "schema": SNOWFLAKE_SCHEMA,
    }
    if SNOWFLAKE_ROLE:
        connection_options["role"] = SNOWFLAKE_ROLE

    return snowflake.connector.connect(**connection_options)


def download_from_rustfs(rustfs_client, file_name: str, local_file: Path):
    object_key = f"{RUSTFS_PREFIX}{file_name}"
    logger.info("Downloading s3://%s/%s", BUCKET_NAME, object_key)
    rustfs_client.download_file(BUCKET_NAME, object_key, str(local_file))


def upload_to_stage(snowflake_connection, local_file: Path) -> str:
    """Upload a CSV to the internal Snowflake stage as a gzip file."""
    logger.info("Uploading %s to @%s", local_file.name, SNOWFLAKE_STAGE)

    sql = f"""
        PUT '{local_file.as_uri()}'
        @{SNOWFLAKE_STAGE}
        AUTO_COMPRESS = TRUE
        OVERWRITE = TRUE
    """

    with snowflake_connection.cursor() as cursor:
        cursor.execute(sql)
        put_results = cursor.fetchall()

    if not put_results:
        raise RuntimeError(f"Snowflake PUT returned no result for {local_file.name}")

    # AUTO_COMPRESS creates the staged name <original filename>.gz.
    staged_file_name = f"{local_file.name}.gz"
    logger.info("Staged file: %s", staged_file_name)
    return staged_file_name


def copy_into_bronze(snowflake_connection, stage_file_name: str, table_name: str,) -> int:
    """Refresh one Bronze table safely; never append the same snapshot twice."""
    target_table = (
        f"{SNOWFLAKE_DATABASE}.{SNOWFLAKE_SCHEMA}.{table_name}"
    )
    # A TEMPORARY table is scoped to this Snowflake session, so it is isolated
    # from other runs and disappears when the connection closes.
    temp_table = (
        f"{SNOWFLAKE_DATABASE}.{SNOWFLAKE_SCHEMA}.TMP_LOAD_{table_name}"
    )

    with snowflake_connection.cursor() as cursor:
        logger.info("Creating temporary load table for %s", target_table)
        cursor.execute(
            f"CREATE OR REPLACE TEMPORARY TABLE {temp_table} LIKE {target_table}"
        )

        logger.info("Copying %s into temporary table", stage_file_name)
        cursor.execute(
            f"""
            COPY INTO {temp_table}
            FROM @{SNOWFLAKE_STAGE}
            FILES = ('{stage_file_name}')
            ON_ERROR = 'ABORT_STATEMENT'
            """
        )
        copy_results = cursor.fetchall()

        # Snowflake COPY INTO result columns include ROWS_LOADED at index 3.
        rows_loaded = sum(int(row[3] or 0) for row in copy_results)

        #Verify that rows were actually loaded from the staged file.
        # If the loaded file is empty or missing data, abort immediately.
        if not copy_results or rows_loaded == 0:
            raise RuntimeError(
                f"No rows loaded from {stage_file_name}; "
                f"{target_table} was not changed. Results: {copy_results}"
            )

        # Validate that Snowflake's reported loaded rows match the actual table rows count
        cursor.execute(f"SELECT COUNT(*) FROM {temp_table}")
        temp_row_count = int(cursor.fetchone()[0])
        if temp_row_count != rows_loaded:
            raise RuntimeError(
                f"Row-count validation failed for {stage_file_name}: "
                f"COPY reported {rows_loaded}, temporary table contains "
                f"{temp_row_count}. {target_table} was not changed."
            )

        # Replace only after COPY has completed successfully. 
        cursor.execute(
            f"""
            INSERT OVERWRITE INTO {target_table}
            SELECT *
            FROM {temp_table}
            """
        )

    logger.info("Refreshed %s with %s rows", target_table, rows_loaded)
    return rows_loaded


def main():
    logger.info("Starting RustFS -> Snowflake Bronze full refresh")

    rustfs_client = create_rustfs_client()
    snowflake_connection = create_snowflake_connection()

    try:
        with tempfile.TemporaryDirectory() as temp_dir:
            temp_dir_path = Path(temp_dir)

            for file_name, table_name in FILE_TO_TABLE.items():
                logger.info("Processing %s -> %s", file_name, table_name)
                local_file = temp_dir_path / file_name

                try:
                    # 1. Download the original CSV from RustFS.
                    download_from_rustfs(rustfs_client, file_name, local_file)

                    # 2. Upload the CSV to the internal Snowflake stage.
                    stage_file_name = upload_to_stage(
                        snowflake_connection,
                        local_file,
                    )

                    # 3. Load into a temporary table, then replace Bronze contents.
                    rows_loaded = copy_into_bronze(
                        snowflake_connection,
                        stage_file_name,
                        table_name,
                    )
                    logger.info(
                        "Completed %s -> %s (%s rows)",
                        file_name,
                        table_name,
                        rows_loaded,
                    )
                except Exception:
                    logger.exception(
                        "Failed processing %s -> %s",
                        file_name,
                        table_name,
                    )
                    raise
    finally:
        snowflake_connection.close()

    logger.info("RustFS -> Snowflake Bronze ingestion completed successfully")


if __name__ == "__main__":
    main()
