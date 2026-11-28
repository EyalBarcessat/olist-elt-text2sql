SELECT      {{ dbt_utils.generate_surrogate_key(['oi.order_id', 'oi.order_item_id']) }} AS order_item_key,
            oi.order_id,
            dc.customer_key,
            oi.product_id,
            oi.seller_id,
            dof.order_flag_key,
            o.purchased_at,
            oi.shipping_limit_at,
            TO_NUMBER(TO_CHAR(CAST(o.purchased_at AS DATE), 'YYYYMMDD'))            AS purchased_date_key,
            TO_NUMBER(TO_CHAR(CAST(oi.shipping_limit_at AS DATE), 'YYYYMMDD'))      AS shipping_limit_date_key,
            oi.price,
            oi.freight_value
FROM        {{ ref('stg_order_items') }} oi
INNER JOIN  {{ ref('stg_orders') }} o           ON 
            oi.order_id = o.order_id
LEFT JOIN   {{ ref('stg_customers') }} c        ON 
            o.customer_id = c.customer_id
LEFT JOIN   {{ ref('dim_customers') }} dc       ON 
            c.customer_unique_id = dc.customer_unique_id    AND 
            o.purchased_at >= dc.valid_from                 AND 
            o.purchased_at < dc.valid_to
LEFT JOIN   {{ ref('int_order_delivery') }} d   ON 
            o.order_id = d.order_id
LEFT JOIN   {{ ref('int_order_reviews') }} r    ON 
            o.order_id = r.order_id
LEFT JOIN   {{ ref('dim_order_flags') }} dof    ON 
            dof.order_status = o.order_status               AND 
            dof.is_late = d.is_late                         AND 
            dof.has_review = (r.review_id IS NOT NULL)