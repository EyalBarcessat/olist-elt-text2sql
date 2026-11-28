SELECT      s.seller_id,
            s.zip_code_prefix,
            s.city,
            s.state,
            g.latitude,
            g.longitude

FROM        {{ ref('stg_sellers') }} s
LEFT JOIN   {{ ref('int_geolocation') }} g ON 
            s.zip_code_prefix = g.zip_code_prefix
