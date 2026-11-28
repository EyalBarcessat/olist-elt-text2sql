SELECT  {{ dbt_utils.generate_surrogate_key(['customer_unique_id', 'valid_from']) }} AS customer_key,
        customer_unique_id,
        zip_code_prefix,
        city,
        state,
        valid_from,
        valid_to,
        is_current

FROM    {{ ref('int_customer_history') }}
