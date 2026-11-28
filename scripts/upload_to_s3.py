import os
import boto3
from pathlib import Path
from botocore.client import Config
import logging
from dotenv import load_dotenv


logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

BASE_DIR = Path(__file__).resolve().parents[1]
LOCAL_DATASET_DIR = BASE_DIR / "olist_dataset"

load_dotenv(BASE_DIR / ".env")

RUSTFS_URL = os.getenv("RUSTFS_URL", "http://localhost:9000")
ACCESS_KEY = os.getenv("RUSTFS_ACCESS_KEY")
SECRET_KEY = os.getenv("RUSTFS_SECRET_KEY")
BUCKET_NAME = "olist"



def upload_olist_dataset(s3_client: boto3.client):    
    csv_files = list(LOCAL_DATASET_DIR.glob("*.csv"))
    if not csv_files:
        raise FileNotFoundError(f"No CSV files found in {LOCAL_DATASET_DIR}")

    failures: list[tuple[str, Exception]] = []
    for file_path in csv_files:
        destination_key = f"raw/{file_path.name}"
        try:
            logger.info(f"Uploading {file_path.name} -> s3://{BUCKET_NAME}/{destination_key}")
            s3_client.upload_file(
                Filename=str(file_path),
                Bucket=BUCKET_NAME,
                Key=destination_key,
            )
            logger.info(f"Successfully uploaded {file_path.name}")
        except Exception as exc:
            logger.exception("Failed to upload %s", file_path.name)
            failures.append((file_path.name, exc))

    if failures:
        failed_files = ", ".join(file_name for file_name, _ in failures) 
        raise RuntimeError(
            f"Failed to upload dataset files: {failed_files}"
        ) from failures[0][1] # raise the first exception for context and shows the names of the failed files in an error message


def main():
    s3_client = boto3.client(
        "s3",
        endpoint_url=RUSTFS_URL,
        aws_access_key_id=ACCESS_KEY,
        aws_secret_access_key=SECRET_KEY,
        config=Config(signature_version="s3v4"),
        region_name="il-central-1",
    )   
    upload_olist_dataset(s3_client)
    logger.info("Ingestion pipeline completed.")

if __name__ == "__main__":
    main()