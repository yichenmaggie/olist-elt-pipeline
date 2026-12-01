-- Date dimension: one row per calendar day, 2016-01-01 to 2018-12-31.
-- Range covers full years around the data (purchases 2016-09 to 2018-10,
-- latest estimated delivery 2018-11).

with date_spine as (

    {{ dbt_utils.date_spine(
        datepart="day",
        start_date="cast('2016-01-01' as date)",
        end_date="cast('2019-01-01' as date)"
    ) }}

),

final as (

    select
        cast(date_day as date)                    as date_day,      -- primary key
        year(date_day)                            as year,
        quarter(date_day)                         as quarter,
        month(date_day)                           as month,
        monthname(date_day)                       as month_name,    -- e.g. 'Jan'
        day(date_day)                             as day_of_month,
        dayofweekiso(date_day)                    as day_of_week,   -- 1 = Monday, 7 = Sunday
        dayname(date_day)                         as day_name,      -- e.g. 'Mon'
        weekiso(date_day)                         as week_of_year,
        dayofweekiso(date_day) in (6, 7)          as is_weekend
    from date_spine

)

select * from final
