SELECT  NULLIF(TRIM(geolocation_zip_code_prefix), '')   AS zip_code_prefix,
        geolocation_lat                                 AS latitude,
        geolocation_lng                                 AS longitude,
        INITCAP(NULLIF(TRIM(geolocation_city), ''))     AS city,
        UPPER(NULLIF(TRIM(geolocation_state), ''))      AS state

FROM {{ source('olist_bronze', 'GEOLOCATION') }}