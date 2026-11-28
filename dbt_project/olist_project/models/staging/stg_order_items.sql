SELECT  NULLIF(TRIM(order_id), '')      AS order_id,
        order_item_id,
        NULLIF(TRIM(product_id), '')    AS product_id,
        NULLIF(TRIM(seller_id), '')     AS seller_id,
        shipping_limit_date             AS shipping_limit_at,
        price,
        freight_value

FROM    {{ source('olist_bronze', 'ORDER_ITEMS') }}