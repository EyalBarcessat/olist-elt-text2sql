WITH date_spine
AS
(
    {{ dbt_utils.date_spine(
        datepart = "day",
        start_date = "TO_DATE('2016-09-01')",
        end_date = "TO_DATE('2018-12-01')"
    )}}
)

SELECT 
    TO_NUMBER(TO_CHAR(date_day, 'YYYYMMDD')) AS date_key,
    date_day AS calendar_date,
    YEAR(date_day) AS year,
    QUARTER(date_day) AS quarter,
    TO_VARCHAR(YEAR(date_day))
        || '-Q'
        || TO_VARCHAR(QUARTER(date_day)) AS year_quarter,
    MONTH(date_day) AS month,
    
    MONTHNAME(date_day)    AS month_name,
    
    TO_VARCHAR(YEAR(date_day))
        || '-'
        || LPAD(TO_VARCHAR(MONTH(date_day)), 2, '0')
        AS year_month,
        
    DAY(date_day) AS day,
    
    DAYOFWEEK(date_day) + 1 AS day_of_week,
    
    CASE DAYOFWEEK(date_day) + 1
        WHEN 1 THEN 'Sunday'
        WHEN 2 THEN 'Monday'
        WHEN 3 THEN 'Tuesday'
        WHEN 4 THEN 'Wednesday'
        WHEN 5 THEN 'Thursday'
        WHEN 6 THEN 'Friday'
        WHEN 7 THEN 'Saturday'
    END AS day_of_week_name,
    
    (DAYOFWEEK(date_day) + 1) IN (1, 7) AS is_weekend

FROM date_spine