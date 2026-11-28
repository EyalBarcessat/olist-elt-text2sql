SELECT  order_id,
        purchased_at,
        delivered_to_customer_at
FROM    {{ ref('fact_order_process') }}
WHERE   delivered_to_customer_at IS NOT NULL    AND 
        purchased_at IS NOT NULL                AND 
        delivered_to_customer_at < purchased_at