{{
  config(
    materialized='incremental',
    format='parquet',
    non_null_unique_key=['dt', 'site_id', 'selected_variation_type', 'cohort'],
    incremental_strategy='merge',
    properties={
      "format": "'PARQUET'",
      "partitioning": "ARRAY['YEAR(dt)']",
      "location": generate_location(model['config']['schema'], model['name']),
    }
  )
}}

-- Тот же funnel с дополнительным разрезом cohort ∈ {new, old}:
--   new  — site_session_id впервые появился в окне (first_visit_dt >= dt)
--   old  — был раньше (first_visit_dt <  dt)
-- Cohort joinится из dm_user_first_visit (не из full-scan exchange_landing).

with src as (
    select
        f.*,
        case
            when fv.first_visit_dt is null         then 'unknown'
            when fv.first_visit_dt >= f.dt          then 'new'
            else 'old'
        end as cohort
    from {{ ref('dm_abt_landing_facts') }} f
    left join {{ ref('dm_user_first_visit') }} fv
           on f.site_session_id = fv.site_session_id
    where 1=1
      {% if is_incremental() %}
        and f.dt >= (select dt0 from {{ ref('abt_time_window') }})
        and f.dt <= date('{{ var("ds") }}')
      {% else %}
        and f.dt >= date('{{ var("abt_start_date") }}')
        and f.dt <= date('{{ var("ds") }}')
      {% endif %}
      {% if var("abt_exclude_rechoice_button", true) %}
        and (f.trigger_type is null or f.trigger_type <> 'rechoice_button')
      {% endif %}
)

select
    dt,
    site_id,
    selected_variation_type,
    cohort,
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
group by 1, 2, 3, 4
