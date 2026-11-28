SELECT  NULLIF(TRIM(product_category_name), '') AS original_category_name,
        INITCAP(
            REPLACE(
                NULLIF(TRIM(product_category_name_english), ''),
                '_',
                ' '
            )
        ) AS translated_category_name

FROM    {{ source('olist_bronze', 'CATEGORY_TRANSLATION') }}