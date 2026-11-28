WITH order_flag_base 
AS 
(
    SELECT      o.order_status,
                d.is_late,
                CASE WHEN r.review_id IS NOT NULL THEN TRUE ELSE FALSE END      AS has_review
    FROM        {{ ref('stg_orders') }} o
    LEFT JOIN   {{ ref('int_order_delivery') }} d   ON 
                o.order_id = d.order_id
    LEFT JOIN   {{ ref('int_order_reviews') }} r    ON 
                o.order_id = r.order_id
)

SELECT  DISTINCT {{ dbt_utils.generate_surrogate_key(['order_status', 'is_late', 'has_review']) }} AS order_flag_key,
        order_status,
        is_late,
        has_review
FROM    order_flag_base
