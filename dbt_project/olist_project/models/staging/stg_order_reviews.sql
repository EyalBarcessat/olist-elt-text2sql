SELECT  NULLIF(TRIM(review_id), '')                 AS review_id,
        NULLIF(TRIM(order_id), '')                  AS order_id,
        review_score,
        NULLIF(TRIM(review_comment_title), '')      AS review_comment_title,
        NULLIF(TRIM(review_comment_message), '')    AS review_comment_message,
        review_creation_date                        AS review_created_at,
        review_answer_timestamp                     AS review_answered_at
FROM    {{ source('olist_bronze', 'ORDER_REVIEWS') }}

