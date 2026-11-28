SELECT  f.order_id,
        f.delivered_to_customer_at,
        f.estimated_delivery_at,
        flags.is_late
FROM    {{ ref('fact_order_process') }} f
JOIN    {{ ref('dim_order_flags') }} flags
    ON  f.order_flag_key = flags.order_flag_key
WHERE   f.delivered_to_customer_at IS NOT NULL                                      AND
        f.estimated_delivery_at IS NOT NULL                                         AND
        flags.is_late != (COALESCE(f.delivered_to_customer_at::DATE, CURRENT_DATE()) > f.estimated_delivery_at::DATE)