SELECT  NULLIF(TRIM(seller_id), '')                 AS seller_id,
        NULLIF(TRIM(seller_zip_code_prefix), '')    AS zip_code_prefix,
        initcap(NULLIF(TRIM(seller_city), ''))      AS city,
        UPPER(NULLIF(TRIM(seller_state), ''))       AS state

FROM    {{ source('olist_bronze', 'SELLERS') }}