WITH customer_observations 
AS 
(
    SELECT      cus.customer_unique_id,
                cus.zip_code_prefix,
                cus.city,
                cus.state,
                ord.order_id,
                ord.purchased_at

    FROM        {{ ref('stg_customers') }} cus
    INNER JOIN  {{ ref('stg_orders') }} ord ON 
                cus.customer_id = ord.customer_id
),
    with_previous_values 
AS 
(
    SELECT  customer_unique_id,
            zip_code_prefix,
            city,
            state,
            order_id,
            purchased_at,

            ROW_NUMBER() OVER (
                PARTITION BY customer_unique_id
                ORDER BY purchased_at, order_id
            ) AS row_num,

            LAG(zip_code_prefix) OVER (
                PARTITION BY customer_unique_id
                ORDER BY purchased_at, order_id
            ) AS previous_zip_code_prefix,

            LAG(city) OVER (
                PARTITION BY customer_unique_id
                ORDER BY purchased_at, order_id
            ) AS previous_city,

            LAG(state) OVER (
                PARTITION BY customer_unique_id
                ORDER BY purchased_at, order_id
            ) AS previous_state

    FROM    customer_observations
),
    changes_only 
AS 
(
    SELECT  customer_unique_id,
            zip_code_prefix,
            city,
            state,
            purchased_at

    FROM    with_previous_values

    WHERE   row_num = 1

            OR NOT EQUAL_NULL(
                    zip_code_prefix,
                    previous_zip_code_prefix
            )

            OR NOT EQUAL_NULL(
                    city,
                    previous_city
            )

            OR NOT EQUAL_NULL(
                    state,
                    previous_state
            )

),
    with_valid_to 
AS 
(
    SELECT  customer_unique_id,
            zip_code_prefix,
            city,
            state,

            purchased_at AS valid_from,

            LEAD(purchased_at) OVER (
                PARTITION BY customer_unique_id
                ORDER BY purchased_at
            ) AS valid_to

    FROM    changes_only

)

SELECT  customer_unique_id,
        zip_code_prefix,
        city,
        state,
        valid_from,
        COALESCE(valid_to, TO_TIMESTAMP_NTZ('9999-12-31 00:00:00')) AS valid_to,
        CASE
            WHEN valid_to IS NULL THEN TRUE
            ELSE FALSE
        END AS is_current

FROM    with_valid_to