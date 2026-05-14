{{
  config(
    materialized='incremental',
    format='parquet',
    non_null_unique_key=['dt', 'site_id', 'selected_variation_type'],
    incremental_strategy='merge',
    properties={
      "format": "'PARQUET'",
      "partitioning": "ARRAY['YEAR(dt)']",
      "location": generate_location(model['config']['schema'], model['name']),
    }
  )
}}

-- Дневной funnel-преагрегат для дашборда (без cohort).
-- Гранулярность: (dt, site_id, selected_variation_type).

with src as (
    select *
    from {{ ref('dm_abt_landing_facts') }}
    where 1=1
      {% if is_incremental() %}
        and dt >= (select dt0 from {{ ref('abt_time_window') }})
        and dt <= date('{{ var("ds") }}')
      {% else %}
        and dt >= date('{{ var("abt_start_date") }}')
        and dt <= date('{{ var("ds") }}')
      {% endif %}
      {% if var("abt_exclude_rechoice_button", true) %}
        and (trigger_type is null or trigger_type <> 'rechoice_button')
      {% endif %}
)

select
    dt,
    site_id,
    selected_variation_type,
    count(distinct site_session_id)                                            as users,
    count(distinct exchange_session_id)                                        as sessions,
    count(distinct case when has_view   then site_session_id end)              as view_users,
    count(distinct case when has_click  then site_session_id end)              as click_users,
    count(distinct case when has_accept then site_session_id end)              as accept_users,
    sum(accepts_n)                                                             as accepts_n,
    sum(est_revenue)                                                           as revenue,
    cast(count(distinct case when has_view   then site_session_id end) as double) * 1.0
        / nullif(count(distinct site_session_id), 0)                           as view_rate,
    cast(count(distinct case when has_click  then site_session_id end) as double) * 1.0
        / nullif(count(distinct case when has_view  then site_session_id end), 0) as click_rate,
    cast(count(distinct case when has_accept then site_session_id end) as double) * 1.0
        / nullif(count(distinct case when has_click then site_session_id end), 0) as accept_rate,
    sum(est_revenue) * 1.0 / nullif(count(distinct exchange_session_id), 0)    as lv,
    cast(from_iso8601_timestamp('{{ var("data_interval_start") }}') as timestamp(6) with time zone) as orch_data_interval_start,
    current_timestamp(6) as orch_updated_at
from src
group by 1, 2, 3
