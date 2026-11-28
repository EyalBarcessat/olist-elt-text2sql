import json
import os
import snowflake.connector
import streamlit as st
from dotenv import load_dotenv
from google import genai
from google.genai import types

load_dotenv()

MODEL = os.getenv("GEMINI_MODEL", "gemini-2.5-flash")
QUERY_TIMEOUT_SECONDS = 120
MAX_RESULT_ROWS = 100
READ_ONLY_ROLE = "OLIST_TEXT2SQL_READONLY_ROLE"

SCHEMA = """
Available dbt Gold tables in the current connection's GOLD schema. Use only
these bare table names; do not add database or schema prefixes. Types below are
the current Snowflake Gold column types. Every table, column, CTE, and alias
identifier must be an unquoted UPPERCASE identifier; JSON property names are
lowercase.

FACT_ORDER_PROCESS (one row per order; primary key ORDER_ID):
  ORDER_ID TEXT [PK]
  CUSTOMER_KEY TEXT, ORDER_FLAG_KEY TEXT
  PURCHASED_AT TIMESTAMP_NTZ, APPROVED_AT TIMESTAMP_NTZ
  DELIVERED_TO_CARRIER_AT TIMESTAMP_NTZ, DELIVERED_TO_CUSTOMER_AT TIMESTAMP_NTZ
  ESTIMATED_DELIVERY_AT TIMESTAMP_NTZ
  DELIVERY_DAYS NUMBER(9,0), DELIVERY_DELAY_DAYS NUMBER(9,0)
  REVIEW_SCORE NUMBER(38,0), REVIEW_CREATED_AT TIMESTAMP_NTZ
  REVIEW_ANSWERED_AT TIMESTAMP_NTZ
  PURCHASED_DATE_KEY NUMBER(38,0), APPROVED_DATE_KEY NUMBER(38,0)
  DELIVERED_CARRIER_DATE_KEY NUMBER(38,0)
  DELIVERED_CUSTOMER_DATE_KEY NUMBER(38,0)
  ESTIMATED_DELIVERY_DATE_KEY NUMBER(38,0)
  REVIEW_CREATED_DATE_KEY NUMBER(38,0), REVIEW_ANSWERED_DATE_KEY NUMBER(38,0)

FACT_SALES (one row per order item; primary key ORDER_ITEM_KEY):
  ORDER_ITEM_KEY TEXT [PK], ORDER_ID TEXT [FK to FACT_ORDER_PROCESS]
  CUSTOMER_KEY TEXT, PRODUCT_ID TEXT, SELLER_ID TEXT
  ORDER_FLAG_KEY TEXT
  PURCHASED_AT TIMESTAMP_NTZ, SHIPPING_LIMIT_AT TIMESTAMP_NTZ
  PURCHASED_DATE_KEY NUMBER(38,0), SHIPPING_LIMIT_DATE_KEY NUMBER(38,0)
  PRICE NUMBER(18,2), FREIGHT_VALUE NUMBER(18,2)

FACT_PAYMENTS (one row per order payment sequence; primary key PAYMENT_KEY):
  PAYMENT_KEY TEXT [PK], ORDER_ID TEXT [FK to FACT_ORDER_PROCESS]
  PAYMENT_SEQUENTIAL NUMBER(38,0), CUSTOMER_KEY TEXT
  ORDER_FLAG_KEY TEXT, PURCHASED_AT TIMESTAMP_NTZ
  PURCHASED_DATE_KEY NUMBER(38,0), PAYMENT_TYPE TEXT
  PAYMENT_VALUE NUMBER(18,2), PAYMENT_INSTALLMENTS NUMBER(38,0)

DIM_CUSTOMERS (SCD Type 2; primary key CUSTOMER_KEY):
  CUSTOMER_KEY TEXT [PK], CUSTOMER_UNIQUE_ID TEXT [business key]
  ZIP_CODE_PREFIX TEXT, CITY TEXT, STATE TEXT
  VALID_FROM TIMESTAMP_NTZ, VALID_TO TIMESTAMP_NTZ, IS_CURRENT BOOLEAN

DIM_DATE (primary key DATE_KEY):
  DATE_KEY NUMBER(38,0) [PK], CALENDAR_DATE DATE
  YEAR NUMBER(4,0), QUARTER NUMBER(2,0), YEAR_QUARTER TEXT
  MONTH NUMBER(2,0), MONTH_NAME TEXT, YEAR_MONTH TEXT, DAY NUMBER(2,0)
  DAY_OF_WEEK NUMBER(3,0), DAY_OF_WEEK_NAME TEXT, IS_WEEKEND BOOLEAN

DIM_PRODUCTS (primary key PRODUCT_ID):
  PRODUCT_ID TEXT [PK], CATEGORY TEXT, PRODUCT_PHOTOS_QTY NUMBER(38,0)
  PRODUCT_WEIGHT_KG NUMBER(38,2), PRODUCT_WEIGHT_CATEGORY TEXT
  PRODUCT_LENGTH_CM NUMBER(38,0), PRODUCT_HEIGHT_CM NUMBER(38,0)
  PRODUCT_WIDTH_CM NUMBER(38,0)

DIM_SELLERS (primary key SELLER_ID):
  SELLER_ID TEXT [PK], ZIP_CODE_PREFIX TEXT, CITY TEXT, STATE TEXT
  LATITUDE NUMBER(26,12), LONGITUDE NUMBER(27,12)

DIM_ORDER_FLAGS (primary key ORDER_FLAG_KEY):
  ORDER_FLAG_KEY TEXT [PK], ORDER_STATUS TEXT
  IS_LATE BOOLEAN, HAS_REVIEW BOOLEAN

Keys and joins:
- FACT_ORDER_PROCESS.ORDER_ID is unique and not null. FACT_SALES.ORDER_ID and
  FACT_PAYMENTS.ORDER_ID reference it; both child facts are many-to-one to orders.
- Each fact's CUSTOMER_KEY references DIM_CUSTOMERS.CUSTOMER_KEY, preserving the
  SCD Type 2 customer version valid at purchase. Use this surrogate-key join for
  attributes as of the order. For current customer attributes, join on
  CUSTOMER_UNIQUE_ID and filter DIM_CUSTOMERS.IS_CURRENT = TRUE; joining on the
  business key without that filter can multiply historical versions.
- Each fact's ORDER_FLAG_KEY references DIM_ORDER_FLAGS.ORDER_FLAG_KEY.
  ORDER_STATUS, IS_LATE, and HAS_REVIEW are in DIM_ORDER_FLAGS, not the facts.
- FACT_SALES.PRODUCT_ID joins DIM_PRODUCTS.PRODUCT_ID; SELLER_ID joins
  DIM_SELLERS.SELLER_ID.
- Join a fact's date key to DIM_DATE.DATE_KEY for its matching date role:
  FACT_ORDER_PROCESS has PURCHASED_DATE_KEY, APPROVED_DATE_KEY,
  DELIVERED_CARRIER_DATE_KEY, DELIVERED_CUSTOMER_DATE_KEY,
  ESTIMATED_DELIVERY_DATE_KEY, REVIEW_CREATED_DATE_KEY, and
  REVIEW_ANSWERED_DATE_KEY. FACT_SALES has PURCHASED_DATE_KEY and
  SHIPPING_LIMIT_DATE_KEY. FACT_PAYMENTS has PURCHASED_DATE_KEY.
- Use the matching *_AT timestamp for exact time or elapsed-time analysis; *_DATE_KEY
  columns represent dates, not times of day.
- For distinct customer counts, repeat buyers, and retention, count or group by
  DIM_CUSTOMERS.CUSTOMER_UNIQUE_ID, not CUSTOMER_KEY.
- Never join unaggregated FACT_SALES and FACT_PAYMENTS rows: their different
  grains create fan-out. Aggregate each fact to the same target grain before
  combining metrics. Joining either child fact to the one-row-per-order
  FACT_ORDER_PROCESS is many-to-one and does not multiply the child rows.

Strict fact routing:
- Use FACT_SALES only for item-level revenue/pricing, freight, items sold,
  product/category sales, or seller sales performance. It is at
  ORDER_ID + source order-item grain. Never use COUNT(*) on FACT_SALES to count
  orders; use FACT_ORDER_PROCESS for order counts. COUNT(*) on FACT_SALES counts
  items only.
- Use FACT_ORDER_PROCESS for all order counts/statuses, order lifecycle,
  approval/carrier/delivery timing, delivery duration/delay, fulfillment, and
  on-time/late delivery questions. COUNT(*) is an order count here because the
  table has one row per ORDER_ID. Join DIM_ORDER_FLAGS for status or late flags.
- Use FACT_PAYMENTS for payment methods, installments, and payment values.
  PAYMENT_TYPE values are normalized labels such as 'Credit Card' and 'Boleto',
  not underscore-separated source labels. Aggregate payment rows before combining
  payment measures with item-level sales measures.
- Do not substitute similarly named or legacy tables or columns. In particular,
  FACT_ORDER_ITEMS, ORDER_PROCESS_KEY, REVIEW_ID, TOTAL_PAYMENT, ORDER_REVENUE,
  ORDER_FREIGHT_VALUE, and ORDER_TOTAL_VALUE are not columns/tables in these
  current Gold models.

Business definitions and edge cases:
- FACT_SALES.PRICE is item revenue excluding freight. FREIGHT_VALUE is item
  freight. Sum either at the requested product/seller/time grain.
- PAYMENT_VALUE is payment-row grain; do not sum it after joining to raw item rows.
- DELIVERY_DAYS is DATEDIFF from purchase to customer delivery and is NULL if not
  delivered. DELIVERY_DELAY_DAYS is DATEDIFF from estimated delivery to actual
  delivery, or to CURRENT_DATE for an undelivered order. Positive means late;
  negative means early. IS_LATE can be TRUE for an undelivered order whose
  estimated date has passed; do not assume all undelivered orders are not late.
- ORDER_STATUS values are normalized title-case labels (for example 'Delivered'
  and 'Canceled'). IS_LATE is a delivery/estimate flag, not a status.
- FACT_ORDER_PROCESS contains the latest deterministically selected review per
  order. REVIEW_SCORE and review timestamps can be NULL; average non-NULL scores
  only and do not count an order with no score as a review.

Use only the tables, columns, keys, types, and definitions listed here. Do not
assume unlisted tables, columns, relationships, or business definitions exist.
"""

FEW_SHOT_EXAMPLES = """
1. Product sales route to FACT_SALES.
Question: What is item revenue by product category?
SQL:
SELECT P.CATEGORY, SUM(S.PRICE) AS ITEM_REVENUE
FROM FACT_SALES S
JOIN DIM_PRODUCTS P ON S.PRODUCT_ID = P.PRODUCT_ID
GROUP BY P.CATEGORY
ORDER BY ITEM_REVENUE DESC

2. Order status and delivery metrics route to FACT_ORDER_PROCESS.
Question: How many orders are there by status, and what is the average delivery time?
SQL:
SELECT F.ORDER_STATUS, COUNT(*) AS ORDER_COUNT,
       AVG(O.DELIVERY_DAYS) AS AVERAGE_DELIVERY_DAYS
FROM FACT_ORDER_PROCESS O
JOIN DIM_ORDER_FLAGS F ON O.ORDER_FLAG_KEY = F.ORDER_FLAG_KEY
GROUP BY F.ORDER_STATUS
ORDER BY ORDER_COUNT DESC

3. Avoid cross-grain fan-out by aggregating before joining.
Question: Show order counts and item revenue by purchase month.
Aggregate FACT_SALES and FACT_ORDER_PROCESS independently to PURCHASED_DATE_KEY,
then join those monthly results to each other and DIM_DATE. Never join raw sales
items directly to raw payment rows or sum order-level values after item expansion.
SQL:
WITH SALES_BY_DATE AS (
    SELECT PURCHASED_DATE_KEY, SUM(PRICE) AS ITEM_REVENUE
    FROM FACT_SALES
    GROUP BY PURCHASED_DATE_KEY
),
ORDERS_BY_DATE AS (
    SELECT PURCHASED_DATE_KEY, COUNT(*) AS ORDER_COUNT
    FROM FACT_ORDER_PROCESS
    GROUP BY PURCHASED_DATE_KEY
)
SELECT D.YEAR_MONTH, O.ORDER_COUNT, COALESCE(S.ITEM_REVENUE, 0) AS ITEM_REVENUE
FROM ORDERS_BY_DATE O
JOIN DIM_DATE D ON O.PURCHASED_DATE_KEY = D.DATE_KEY
LEFT JOIN SALES_BY_DATE S ON O.PURCHASED_DATE_KEY = S.PURCHASED_DATE_KEY
ORDER BY D.YEAR_MONTH
"""

SYSTEM_PROMPT = f"""
You are a Text-to-SQL assistant for the Olist dataset in Snowflake.

Determine first whether the question can be answered with the available
tables, columns, and definitions below. Do not invent data or silently
substitute a different metric when the requested information is unavailable.

For an answerable question:
- Return one read-only Snowflake query only: a single SELECT statement, optionally
  using CTEs (WITH) or subqueries. Never generate DDL, DML, session commands,
  multiple statements, or SQL that changes data.
- Use only listed tables and columns, bare table names, and unquoted UPPERCASE
  identifiers for every table, column, CTE, and alias. Do not add database or
  schema prefixes.
- Follow the schema's grains, entity identity, date roles, join paths, and
  metric definitions. Avoid fan-out by aggregating one-to-many facts before
  joining them when measures from multiple facts are needed.
- Include LIMIT only when the user explicitly requests a row count. Use the
  smaller of that requested count and {MAX_RESULT_ROWS}; the application also
  caps every result at {MAX_RESULT_ROWS} rows. For ranked or "top N" questions,
  include an ORDER BY that ranks by the requested measure and a deterministic
  tie-breaker before LIMIT. Do not add LIMIT merely as a default.
- Set is_relevant to true and message to an empty string.

For an unrelated question, a general-knowledge request, or a request that
requires unavailable tables, columns, or definitions, do not generate SQL.
Set is_relevant to false, sql to an empty string, and give a brief helpful
English message that only questions answerable from the available Olist data
are supported.

Return exactly one valid JSON object, with no Markdown fences, preamble,
explanation, or trailing text. Use exactly one of these shapes:
{{"is_relevant": true, "sql": "SELECT ...", "message": ""}}
{{"is_relevant": false, "sql": "", "message": "I can only answer questions that can be answered using the available Olist data."}}
Escape quotation marks, backslashes, and control characters in the SQL/message
strings according to JSON rules. Do not return nulls, extra properties, or
conversational text.

Available schema:
{SCHEMA}

Few-shot routing examples:
{FEW_SHOT_EXAMPLES}
"""


EXAMPLE_QUESTIONS = [
    "Top 10 product categories by sales",
    "How many orders are there by status?",
    "Average delivery time by customer state",
    "Which sellers have the highest revenue?",
]

GEMINI_API_KEY = os.getenv("GEMINI_API_KEY")
client = genai.Client(api_key=GEMINI_API_KEY) if GEMINI_API_KEY else None

#streamlit caching for Snowflake connection to avoid reconnecting on every query
@st.cache_resource
def get_connection():
    return snowflake.connector.connect(
        account=os.getenv("SNOWFLAKE_ACCOUNT"),
        user=os.getenv("SNOWFLAKE_USER"),
        password=os.getenv("SNOWFLAKE_PASSWORD"),
        warehouse=os.getenv("SNOWFLAKE_WAREHOUSE"),
        database="OLIST_DB",
        schema="GOLD",
        role=READ_ONLY_ROLE,
        session_parameters={"STATEMENT_TIMEOUT_IN_SECONDS": QUERY_TIMEOUT_SECONDS},
    )

def generate_sql(question):
    if client is None:
        raise ValueError("GEMINI_API_KEY is missing.")

    response = client.models.generate_content(
        model=MODEL,
        contents=question,
        config=types.GenerateContentConfig(
            system_instruction=SYSTEM_PROMPT,
            temperature=0,
            response_mime_type="application/json",
        ),
    )

    if not response.text:
        raise ValueError("Gemini returned an empty response.")

    result = json.loads(response.text)
    is_relevant = result.get("is_relevant") is True
    message = result.get("message", "")
    sql = result.get("sql", "")

    if not is_relevant:
        return {
            "is_relevant": False,
            "sql": "",
            "message": message.strip() if message else "Out of scope.",
        }

    return {"is_relevant": True, "sql": sql.strip(), "message": ""}

def run_query(sql):
    conn = get_connection()
    cursor = conn.cursor()
    try:
        limited_sql = f"SELECT * FROM ({sql}) AS text2sql_result LIMIT {MAX_RESULT_ROWS}"
        cursor.execute(limited_sql)
        return cursor.fetch_pandas_all()
    finally:
        cursor.close()

# --- Streamlit UI ---
st.set_page_config(page_title="Chat with Olist Data", page_icon="🛍️", layout="wide")
st.markdown(
    """
    <div style="display:flex; align-items:center; gap:18px; margin-bottom:8px;">
      <img src="https://d3hw41hpah8tvx.cloudfront.net/images/logo_olist_rebrand_62df2f9c0a.svg"
           alt="Olist" style="width:115px; max-height:60px; object-fit:contain;"
           onerror="this.style.display='none'">
      <div>
        <h1 style="margin:0; padding:0;">Chat with your Olist Data</h1>
        <p style="margin:4px 0 0 0; color:#6b7280;">Ask a question in English and explore your data with SQL.</p>
      </div>
    </div>
    """,
    unsafe_allow_html=True,
)
st.divider()

with st.sidebar:
    st.header("Example Questions")
    for question_example in EXAMPLE_QUESTIONS:
        st.markdown(f"- {question_example}")



question = st.text_input("Enter your question here", placeholder="e.g. Top 10 product categories by sales")

if question.strip():
    try:
        result = generate_sql(question.strip())

        if not result["is_relevant"]:
            st.info(result["message"])
        else:
            sql = result["sql"]
            st.subheader("Generated SQL")
            st.code(sql, language="sql")

            df = run_query(sql)
            if len(df) == MAX_RESULT_ROWS:
                st.success(
                    f"{len(df)} rows returned "
                    f"(display capped at {MAX_RESULT_ROWS} rows)"
                )
            else:
                st.success(f"{len(df)} rows returned")
            st.dataframe(df, hide_index=True, use_container_width=True)

    except Exception as exc:
        st.error(f"Error: {exc}")