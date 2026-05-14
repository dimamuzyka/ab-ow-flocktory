{{
  config(
    materialized='incremental',
    format='parquet',
    non_null_unique_key=['site_session_id'],
    incremental_strategy='append',
    properties={
      "format": "'PARQUET'",
      "partitioning": "ARRAY['YEAR(first_visit_dt)']",
      "location": generate_location(model['config']['schema'], model['name']),
    }
  )
}}

-- Cohort base: один раз в жизни фиксирует first_visit_at на site_session_id.
-- Снимает full-history скан exchange_landing при каждом открытии дашборда.
-- append-стратегия: записи не апдейтятся, новые сессии добавляются один раз.

with new_sessions as (
    select
        site_session_id,
        min(created_at)        as first_visit_at,
        date(min(created_at))  as first_visit_dt,
        arbitrary(site_id)     as first_site_id
    from {{ source('masterdata_exchange', 'exchange_landing') }}
    where 1=1
      and site_session_id is not null
      {% if is_incremental() %}
        and date(created_at) >= (select dt0 from {{ ref('abt_time_window') }})
        and date(created_at) <= date('{{ var("ds") }}')
      {% else %}
        and date(created_at) >= date('{{ var("abt_start_date") }}')
        and date(created_at) <= date('{{ var("ds") }}')
      {% endif %}
    group by 1
)

select
    n.site_session_id,
    n.first_visit_at,
    n.first_visit_dt,
    n.first_site_id,
    cast(from_iso8601_timestamp('{{ var("data_interval_start") }}') as timestamp(6) with time zone) as orch_data_interval_start,
    current_timestamp(6) as orch_updated_at
from new_sessions n
{% if is_incremental() %}
left join {{ this }} t using (site_session_id)
where t.site_session_id is null
{% endif %}
