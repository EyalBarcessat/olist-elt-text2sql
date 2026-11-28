WITH ranked_reviews 
AS 
(
    SELECT  review_id,
            order_id,
            review_score,
            review_comment_title,
            review_comment_message,
            review_created_at,
            review_answered_at,
            ROW_NUMBER() OVER (
                PARTITION BY order_id
                ORDER BY
                    review_created_at DESC,
                    review_id DESC
            ) AS review_rank
    FROM    {{ ref('stg_order_reviews') }}
)

SELECT  review_id,
        order_id,
        review_score,
        review_comment_title,
        review_comment_message,
        review_created_at,
        review_answered_at
FROM    ranked_reviews
WHERE   review_rank = 1