SELECT  order_id,
        delivered_to_customer_at,
        estimated_delivery_at,
        delivery_delay_days
FROM    {{ ref('fact_order_process') }}
WHERE   estimated_delivery_at IS NOT NULL       AND 
        delivery_delay_days != DATEDIFF(DAY, estimated_delivery_at::DATE, 
                COALESCE(delivered_to_customer_at::DATE, CURRENT_DATE()))