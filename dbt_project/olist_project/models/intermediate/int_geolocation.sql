SELECT      zip_code_prefix,
            AVG(latitude)   AS latitude,
            AVG(longitude)  AS longitude,
            MAX(city)       AS city,
            MAX(state)      AS state
FROM        {{ ref('stg_geolocation') }}
GROUP BY    zip_code_prefix