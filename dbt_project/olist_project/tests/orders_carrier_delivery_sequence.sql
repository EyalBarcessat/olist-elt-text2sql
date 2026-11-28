{{ config(severity='warn') }}

{{ log(
    "WARNING: Olist source contains orders where delivered_to_customer_at is earlier than delivered_to_carrier_at. These records are preserved as known source anomalies.",
    info=true
) }}

SELECT  order_id,
        delivered_to_carrier_at,
        delivered_to_customer_at
FROM    {{ ref('fact_order_process') }}
WHERE   (delivered_to_customer_at IS NOT NULL    AND 
        delivered_to_carrier_at IS NULL )            OR 
        (delivered_to_customer_at < delivered_to_carrier_at)