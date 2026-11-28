SELECT  order_id,
        order_item_key,
        price,
        freight_value
FROM    {{ ref('fact_sales') }}
WHERE   price < 0           OR 
        freight_value < 0