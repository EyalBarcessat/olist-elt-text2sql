SELECT  product_id,
        category,
        product_photos_qty,
        product_weight_kg,
        product_weight_category,
        product_length_cm,
        product_height_cm,
        product_width_cm

FROM    {{ ref('int_products') }}
