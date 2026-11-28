SELECT      o.order_id,
            dc.customer_key,
            dof.order_flag_key, 

            o.purchased_at,           
            o.approved_at,           
            o.delivered_to_carrier_at,           
            o.delivered_to_customer_at,            
            o.estimated_delivery_at,
            d.delivery_days,
            d.days_late                                                                 AS delivery_delay_days,
            r.review_score,
            r.review_created_at,
            r.review_answered_at,
            TO_NUMBER(TO_CHAR(CAST(o.purchased_at AS DATE), 'YYYYMMDD'))                AS purchased_date_key,
            TO_NUMBER(TO_CHAR(CAST(o.approved_at AS DATE), 'YYYYMMDD'))                 AS approved_date_key,
            TO_NUMBER(TO_CHAR(CAST(o.delivered_to_carrier_at AS DATE), 'YYYYMMDD'))     AS delivered_carrier_date_key,
            TO_NUMBER(TO_CHAR(CAST(o.delivered_to_customer_at AS DATE), 'YYYYMMDD'))    AS delivered_customer_date_key,
            TO_NUMBER(TO_CHAR(CAST(o.estimated_delivery_at AS DATE), 'YYYYMMDD'))       AS estimated_delivery_date_key,
            review_created_date.date_key                                                AS review_created_date_key,
            review_answered_date.date_key                                               AS review_answered_date_key--,

FROM        {{ ref('stg_orders') }} o
LEFT JOIN   {{ ref('stg_customers') }} c                ON 
            o.customer_id = c.customer_id
LEFT JOIN   {{ ref('dim_customers') }} dc               ON 
            c.customer_unique_id = dc.customer_unique_id    AND 
            o.purchased_at >= dc.valid_from                 AND 
            o.purchased_at < dc.valid_to
LEFT JOIN   {{ ref('int_order_delivery') }} d           ON 
            o.order_id = d.order_id
LEFT JOIN   {{ ref('int_order_reviews') }} r            ON 
            o.order_id = r.order_id
LEFT JOIN   {{ ref('dim_order_flags') }} dof            ON 
            dof.order_status =o.order_status                AND 
            dof.is_late = d.is_late                         AND 
            dof.has_review = (r.review_id IS NOT NULL)
LEFT JOIN   {{ ref('dim_date') }} review_created_date   ON 
            CAST(r.review_created_at AS DATE) = review_created_date.calendar_date
LEFT JOIN   {{ ref('dim_date') }} review_answered_date  ON 
            CAST(r.review_answered_at AS DATE) = review_answered_date.calendar_date
