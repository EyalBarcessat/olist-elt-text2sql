SELECT  order_id,
        DATEDIFF('day', purchased_at, delivered_to_customer_at)                                                 AS delivery_days,
        CASE
            WHEN delivered_to_customer_at::DATE > estimated_delivery_at::DATE THEN TRUE
            WHEN delivered_to_customer_at IS NULL AND 
                    estimated_delivery_at::DATE < CURRENT_DATE() THEN TRUE 
            ELSE FALSE
        END AS is_late,
        DATEDIFF(DAY, estimated_delivery_at::DATE, COALESCE(delivered_to_customer_at::DATE, CURRENT_DATE()))    AS days_late,
        CASE
            WHEN delivered_to_carrier_at IS NULL AND 
                    delivered_to_customer_at IS NOT NULL THEN FALSE
            WHEN delivered_to_customer_at < delivered_to_carrier_at THEN FALSE
            ELSE TRUE
            END AS is_carrier_delivery_sequence_valid
FROM    {{ ref('stg_orders') }}