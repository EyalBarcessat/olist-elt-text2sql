# Use the official Airflow image with fixed versions.
FROM apache/airflow:3.2.0

USER airflow

# Copy the Python dependencies.
COPY requirements.txt /requirements.txt

# Install dependencies.
RUN pip install --no-cache-dir -r /requirements.txt