# Olist Data Engineering Pipeline and Text-to-SQL

An end-to-end ELT portfolio project that loads the Brazilian Olist e-commerce dataset into Snowflake, transforms it with dbt into analytics-ready dimensional models, and exposes the Gold layer through a natural-language Streamlit application. Apache Airflow orchestrates the pipeline; a Power BI project is also included as a downstream analytics artifact.

## Contents

- [Project overview](#project-overview)
- [Architecture](#architecture)
- [Technology stack](#technology-stack)
- [Data source](#data-source)
- [Data pipeline](#data-pipeline)
- [Warehouse design](#warehouse-design)
- [Apache Airflow](#apache-airflow)
- [dbt](#dbt)
- [Text-to-SQL application](#text-to-sql-application)
- [Power BI](#power-bi)
- [Getting started](#getting-started)
- [Project structure](#project-structure)
- [Future improvements](#future-improvements)

## Project overview

The project turns nine Olist CSV files into a Snowflake warehouse organized into Bronze, Silver, and Gold schemas. The models support analysis of orders, products, sellers, payments, customer history, reviews, and delivery performance. An Airflow DAG sequences ingestion, loading, source tests, and dbt builds. A Streamlit app lets users ask questions about the Gold models in English and inspect the generated SQL and query results.

## Architecture

![End-to-end Olist data architecture](Architecture.png)

```mermaid
flowchart LR
    CSV["Olist dataset<br/>9 CSV files"]

    subgraph Orchestration
        AF["Apache Airflow<br/>olist_pipeline DAG"]
    end

    subgraph Landing["Local object storage"]
        Upload["Python upload script<br/>boto3 / S3 API"]
        RustFS["RustFS<br/>olist/raw/"]
    end

    subgraph Warehouse["Snowflake: OLIST_DB"]
        Bronze["BRONZE<br/>Raw source tables"]
        Silver["SILVER<br/>dbt staging views<br/>and intermediate tables"]
        Gold["GOLD<br/>Dimensional marts"]
    end

    Loader["Python load script<br/>download, PUT, COPY"]
    dbt["dbt Core + dbt-snowflake"]
    App["Streamlit<br/>Text-to-SQL"]
    Gemini["Google Gemini API"]
    User["User"]
    BI["Power BI report<br/>PBIP project"]

    CSV --> Upload --> RustFS --> Loader --> Bronze
    Bronze -->|"dbt sources"| dbt
    dbt -->|"staging and intermediate models"| Silver
    Silver -->|"intermediate refs"| dbt
    dbt -->|"marts"| Gold
    AF -. "runs upload and load tasks" .-> Upload
    AF -. "runs load task" .-> Loader
    AF -. "runs source tests and layer builds" .-> dbt
    User --> App
    App -->|"question / SQL generation"| Gemini
    Gemini -->|"SQL response"| App
    App -->|"read-only query"| Gold
    Gold --> BI
```

Airflow controls task order; the Python scripts and dbt connect to their respective storage systems directly. RustFS provides an S3-compatible local landing zone. The Python loader then stages each CSV in Snowflake before refreshing its Bronze table. dbt maps staging views and intermediate models to Silver, and dimensional marts to Gold. The Streamlit app queries Gold; the repository also contains a Power BI report and semantic-model project.

## Technology stack

| Technology | Purpose |
|---|---|
| Python 3.13+ | Ingestion scripts, Snowflake loading, and the Streamlit application |
| Apache Airflow 3.2.0 | Daily pipeline orchestration with `LocalExecutor` |
| Docker Compose | Local Airflow, PostgreSQL metadata database, and RustFS services |
| RustFS | S3-compatible storage for raw CSV files |
| Snowflake | Warehouse, internal stage, and Bronze/Silver/Gold schemas |
| dbt Core and dbt-snowflake | SQL transformations, model materialization, and data tests |
| Streamlit | Natural-language query interface |
| Google GenAI SDK | Gemini-based SQL generation |
| Power BI Desktop (PBIP) | BI report and semantic-model project |
| `uv` | Python project and dependency management for local development |

## Data source

The project uses the [Brazilian E-Commerce Public Dataset by Olist on Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce), described by its publisher as containing 99,441 orders with product, customer, and review information. The nine CSVs in [`olist_dataset/`](olist_dataset/) represent customers, geolocation, order items, payments, reviews, orders, products, sellers, and product-category translations.

## Data pipeline

1. **Ingest:** `scripts/upload_to_s3.py` uploads every CSV in `olist_dataset/` to the `olist` RustFS bucket under `raw/`, using `boto3` and the S3-compatible API.
2. **Land in Snowflake:** `scripts/load_to_snowflake.py` downloads each object to a temporary local directory, uploads it to the Snowflake internal stage with `PUT`, and loads it to a temporary table with `COPY INTO`. It checks that rows were loaded and the temporary-table count matches before replacing the target Bronze table. This is a full refresh of each source table, not an incremental load.
3. **Transform:** dbt reads the Bronze tables, cleans and standardizes source fields, enriches intermediate models, and builds Gold dimensions and facts.
4. **Test:** dbt source and model tests check keys, nullability, relationships, accepted values, and business rules. Custom SQL tests cover amount and delivery-date/sequence consistency.
5. **Orchestrate:** Airflow runs the upload, load, source-test, staging-build, intermediate-build, and marts-build tasks in sequence.
6. **Serve:** The Streamlit app generates a query against the Gold schema and displays the SQL and results. The included Power BI project is a separate downstream reporting artifact.

## Warehouse design

The warehouse follows a three-layer pattern:

| Layer | Snowflake schema | dbt objects | Responsibility |
|---|---|---|---|
| Bronze (raw) | `BRONZE` | Source tables created by `snowflake_setup/02_bronze_tables.sql` | Preserve source entities with minimal transformations |
| Silver (staging and intermediate) | `SILVER` | Staging views and intermediate tables | Normalize fields, derive attributes, and prepare reusable business logic |
| Gold (marts) | `GOLD` | Dimensional tables | Provide facts and dimensions for reporting and Text-to-SQL |

The Gold facts are separated by grain to avoid mixing order, item, and payment measures:

| Model | Grain |
|---|---|
| `FACT_ORDER_PROCESS` | One row per order; order lifecycle status, timestamps, delivery metrics, and latest review snapshot |
| `FACT_SALES` | One row per source order item, uniquely identified by `ORDER_ITEM_KEY`; item price and freight |
| `FACT_PAYMENTS` | One row per payment sequence (`ORDER_ID`, `PAYMENT_SEQUENTIAL`) |

| Dimension | Modeling notes |
|---|---|
| `DIM_CUSTOMERS` | Inferred Type 2 history of customer location attributes, with a surrogate key per version |
| `DIM_DATE` | Calendar dates from 2016 through 2018, with numeric `YYYYMMDD` keys and calendar attributes |
| `DIM_PRODUCTS` | Product attributes and translated category where available |
| `DIM_SELLERS` | Seller location enriched with aggregated geolocation by postal-code prefix |
| `DIM_ORDER_FLAGS` | A junk dimension for unique combinations of order status and low-cardinality delivery/review flags |

Customer history is inferred from observed customer attributes at order purchase times. `FACT_ORDER_PROCESS` carries the order-level lifecycle fact and latest review snapshot, while `FACT_SALES` and `FACT_PAYMENTS` remain at their respective child-grain facts. Use the customer surrogate key for historical attributes and `CUSTOMER_UNIQUE_ID` when counting the real-world customer across Type 2 versions.

The dimensional keys that connect the facts and dimensions are generated with `dbt_utils.generate_surrogate_key` and stored as text. This keeps customer, order-item, payment, and order-flag keys consistent across dbt builds. Order totals are not stored redundantly in `FACT_ORDER_PROCESS`; item revenue and freight come from `FACT_SALES`, while payment values come from `FACT_PAYMENTS`.

## Apache Airflow

The DAG is [`airflow/dags/orchestrate.py`](airflow/dags/orchestrate.py). It is named `olist_pipeline`, scheduled with `@daily`, starts on 2026-01-01 in the `Asia/Jerusalem` timezone, and has catchup disabled. Its dependency chain is:

```text
upload_to_rustfs
  >> load_bronze_to_snowflake
  >> test_bronze_sources
  >> dbt_staging
  >> dbt_intermediate
  >> dbt_marts
```

The Compose setup uses Airflow's `LocalExecutor` and a PostgreSQL metadata database. DAGs are paused at creation, so unpause `olist_pipeline` in the UI and trigger a run after configuring Snowflake and dbt. With the provided Compose port mapping, the local UI is at `http://localhost:8080`. The Airflow username and password are configured with `_AIRFLOW_WWW_USER_USERNAME` and `_AIRFLOW_WWW_USER_PASSWORD`; replace the example/default values before initialization.

Useful local Docker commands:

```powershell
docker compose up --build -d
docker compose ps
docker compose exec airflow-scheduler airflow dags list
docker compose logs -f airflow-scheduler
docker compose down
```

The Compose file is intended for local development, not as a production deployment configuration.

## dbt

The dbt project is in [`dbt_project/olist_project/`](dbt_project/olist_project/). Its model folders map to Snowflake schemas and materializations in `dbt_project.yml`:

- `models/staging/`: source-aligned, cleaned views in `SILVER`.
- `models/intermediate/`: reusable derived tables in `SILVER`, including customer history, geolocation, product enrichment, delivery calculations, and review selection.
- `models/marts/`: fact and dimension tables in `GOLD`.
- `models/sources/`: Bronze source declarations and source-level tests.
- `tests/`: custom SQL assertions for financial and delivery rules.

The project uses `dbt_utils` for the date spine. The dbt profile is separate from `.env`: create a local `profiles.yml` from [`profiles_example.yml`](dbt_project/olist_project/profiles_example.yml), then supply your own Snowflake account, user, and password. Keep that local profile untracked.

Common commands, run from the repository root after setting up the profile:

```powershell
uv run dbt deps --project-dir .\dbt_project\olist_project --profiles-dir .\dbt_project\olist_project
uv run dbt debug --project-dir .\dbt_project\olist_project --profiles-dir .\dbt_project\olist_project
uv run dbt build --project-dir .\dbt_project\olist_project --profiles-dir .\dbt_project\olist_project
uv run dbt test --project-dir .\dbt_project\olist_project --profiles-dir .\dbt_project\olist_project
```

The Airflow DAG runs source tests with `dbt test --select "source:*"` before building the `staging`, `intermediate`, and `marts` selections.

## Text-to-SQL application

Run [`ai_app/text_to_sql.py`](ai_app/text_to_sql.py) to launch a Streamlit page where users submit questions in English. The app sends the question and a schema/business-rules prompt to the Gemini API, displays the returned SQL, executes it against Snowflake, and renders the result as a table.

![Streamlit Text-to-SQL application](ai_app/preview.png)

The prompt restricts requested SQL to a single read-only `SELECT` over the documented Gold tables. The Snowflake connection uses `OLIST_TEXT2SQL_READONLY_ROLE`, created by `snowflake_setup/01_account_objects.sql`, and sets a 120-second statement timeout. The app also wraps queries to cap returned results at 100 rows. Database permissions are an important enforcement boundary.

The app's current connection code fixes the database to `OLIST_DB`, schema to `GOLD`, and role to `OLIST_TEXT2SQL_READONLY_ROLE`. It reads Snowflake account, user, password, and warehouse from environment variables.

## Power BI

The PBIP project is in [`powerbi/dashboard.pbip`](powerbi/dashboard.pbip). The report definition and Snowflake-backed semantic model are under [`powerbi/dashboard.Report/`](powerbi/dashboard.Report/) and [`powerbi/dashboard.SemanticModel/`](powerbi/dashboard.SemanticModel/), respectively.

The dashboard was built with AI assistance using the Power BI MCP server to author the report and semantic model.

The report currently contains two pages:

- **Executive Command Center**: order volume, item revenue, freight, payment records, revenue composition, payment methods, monthly trends, order status, and seller geography.
- **Operations & Customer Health**: delivery duration and late-delivery metrics, review scores, customer retention and repeat purchasing, customer frequency, and customer-state or order-status filters.

The semantic model uses `FACT_ORDER_PROCESS`, `FACT_SALES`, `FACT_PAYMENTS`, and the Gold dimensions. It includes cross-grain measures that route order counts to the order fact and item or freight amounts to `FACT_SALES`; repeat-customer measures use `CUSTOMER_UNIQUE_ID` to preserve the identity of a logical customer across Type 2 customer versions.

![Power BI data model](powerbi/docs/Data%20Model.png)

![Executive Command Center](powerbi/docs/Executive%20screen.png)

![Operations and Customer Health](powerbi/docs/Operations%20screen.png)

## Getting started

These steps assume PowerShell, Docker Compose, a Snowflake account, and (for local Python commands) Python 3.13+ and `uv`.

### 1. Clone and configure local settings

```powershell
git clone https://github.com/EyalBarcessat/de-pipeline-text2sql.git
Set-Location de-pipeline-text2sql
Copy-Item .env.example .env
Copy-Item .\dbt_project\olist_project\profiles_example.yml .\dbt_project\olist_project\profiles.yml
```

Edit `.env` locally with the required values:

| Variable(s) | Used for |
|---|---|
| `RUSTFS_ACCESS_KEY`, `RUSTFS_SECRET_KEY` | RustFS credentials |
| `RUSTFS_URL` | RustFS endpoint; Compose overrides this inside containers with its service address |
| `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER`, `SNOWFLAKE_PASSWORD` | Snowflake connection credentials |
| `SNOWFLAKE_ROLE` | Optional role for the Python Bronze loader |
| `SNOWFLAKE_WAREHOUSE`, `SNOWFLAKE_DATABASE`, `SNOWFLAKE_SCHEMA` | Loader context; defaults in the script are `OLIST_WH`, `OLIST_DB`, and `BRONZE` |
| `GEMINI_API_KEY` | Gemini API key required by the Text-to-SQL app |
| `GEMINI_MODEL` | Optional Gemini model override; the app's code default is `gemini-2.5-flash` |
| `AIRFLOW_UID` | Optional container user ID |
| `_AIRFLOW_WWW_USER_USERNAME`, `_AIRFLOW_WWW_USER_PASSWORD` | Initial Airflow web user; set these before first initialization |

Replace all sample values, including RustFS and Airflow defaults. Do not commit `.env` or `profiles.yml`. The profile file contains its own Snowflake settings and must also be edited locally; the dbt profile does not automatically read the Snowflake values from `.env`.

### 2. Create Snowflake objects

Run [`snowflake_setup/01_account_objects.sql`](snowflake_setup/01_account_objects.sql) with the `ACCOUNTADMIN` role, replacing its `YOUR_USERNAME` placeholder for the role grants. Then run [`snowflake_setup/02_bronze_tables.sql`](snowflake_setup/02_bronze_tables.sql). These scripts create the warehouse, database, schemas, stage, roles, and nine Bronze tables. Configure the profile and `.env` to use the appropriate Snowflake account, credentials, warehouse, and roles.

### 3. Start the local services and run the DAG

```powershell
docker compose up --build -d
docker compose ps
```

After Airflow is healthy, open `http://localhost:8080`, sign in with the initial web-user values from `.env`, unpause `olist_pipeline`, and trigger it. RustFS exposes its S3 API on `http://localhost:9000` and its console on `http://localhost:9001`. The CSV files are already present in `olist_dataset/`; no separate download step is required.

### 4. Run dbt locally (optional)

Install the project dependencies and fetch the dbt package before running the commands in the [dbt section](#dbt):

```powershell
uv sync
uv run dbt deps --project-dir .\dbt_project\olist_project --profiles-dir .\dbt_project\olist_project
uv run dbt build --project-dir .\dbt_project\olist_project --profiles-dir .\dbt_project\olist_project
```

### 5. Start the Streamlit app

From the repository root, install the Python project dependencies if you have not already, then run:

```powershell
uv sync
uv run streamlit run .\ai_app\text_to_sql.py
```

The app reads `.env` from the project root and requires a working Gemini API key plus Snowflake credentials with the Gold read-only role available to the configured user.

### 6. Open the Power BI project (optional)

Open [`dashboard.pbip`](powerbi/dashboard.pbip) with Power BI Desktop. Its semantic model has Snowflake source settings in the project files; review and configure those for your own Snowflake account before refreshing the report.

## Project structure

```text
.
├── ai_app/
│   ├── text_to_sql.py
│   └── preview.png
├── airflow/
│   └── dags/
│       └── orchestrate.py
├── powerbi/
│   ├── dashboard.pbip
│   ├── dashboard.Report/          # Power BI report definition
│   ├── dashboard.SemanticModel/   # Power BI semantic model
│   └── docs/
│       ├── Data Model.png
│       ├── Executive screen.png
│       └── Operations screen.png
├── dbt_project/
│   └── olist_project/
│       ├── macros/
│       ├── models/
│       │   ├── intermediate/
│       │   ├── marts/
│       │   ├── sources/
│       │   └── staging/
│       ├── tests/
│       ├── dbt_project.yml
│       └── profiles_example.yml
├── olist_dataset/                 # Nine source CSV files
├── scripts/
│   ├── load_to_snowflake.py
│   └── upload_to_s3.py
├── snowflake_setup/
│   ├── 01_account_objects.sql
│   └── 02_bronze_tables.sql
├── docker-compose.yml
├── dockerfile
├── .env.example
├── pyproject.toml
├── requirements.txt
└── uv.lock
```