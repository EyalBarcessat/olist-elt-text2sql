SELECT  NULLIF(TRIM(order_id), '')              AS order_id,
        NULLIF(TRIM(customer_id), '')           AS customer_id,
        INITCAP(NULLIF(TRIM(order_status), '')) AS order_status,
        order_purchase_timestamp                AS purchased_at,
        order_approved_at                       AS approved_at,
        order_delivered_carrier_date            AS delivered_to_carrier_at,
        order_delivered_customer_date           AS delivered_to_customer_at,
        order_estimated_delivery_date           AS estimated_delivery_at

FROM    {{ source('olist_bronze', 'ORDERS') }}