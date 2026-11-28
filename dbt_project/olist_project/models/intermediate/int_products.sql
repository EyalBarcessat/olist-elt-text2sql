SELECT      p.product_id,
            ct.translated_category_name as category,
            p.product_photos_qty,
            round(p.product_weight_g / 1000.0, 2) AS product_weight_kg,
            CASE
                WHEN p.product_weight_g IS NULL
                    THEN 'Unknown'
                WHEN p.product_weight_g <= 0
                    THEN 'Invalid'
                WHEN p.product_weight_g < 1000
                    THEN 'Lightweight'
                WHEN p.product_weight_g < 5000
                    THEN 'Mediumweight'
                ELSE 'Heavyweight'
            END AS product_weight_category,
            p.product_length_cm,
            p.product_height_cm,
            p.product_width_cm
FROM        {{ ref('stg_products') }} p
LEFT JOIN   {{ ref('stg_category_translation') }} ct    ON 
            p.product_category_name = ct.original_category_name