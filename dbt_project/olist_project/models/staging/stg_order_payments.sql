SELECT  NULLIF(TRIM(order_id), '')              AS order_id,
        payment_sequential,   
        REPLACE(
            INITCAP(NULLIF(TRIM(payment_type), '')),
            '_',
            ' '
        ) AS payment_type,
        payment_installments,
        payment_value

FROM    {{ source('olist_bronze', 'ORDER_PAYMENTS') }}
