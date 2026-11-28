SELECT  NULLIF(TRIM(customer_id), '')               AS customer_id,
        NULLIF(TRIM(customer_unique_id), '')        AS customer_unique_id,
        NULLIF(TRIM(customer_zip_code_prefix), '')  AS zip_code_prefix,
        INITCAP(NULLIF(TRIM(customer_city), ''))    AS city,
        UPPER(NULLIF(TRIM(customer_state), ''))     AS state

FROM    {{ source('olist_bronze', 'CUSTOMERS') }}