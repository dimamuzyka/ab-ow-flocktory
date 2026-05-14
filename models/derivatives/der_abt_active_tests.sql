{{
  config(
    materialized='incremental',
    format='parquet',
    non_null_unique_key=['dt', 'site_id'],
    incremental_strategy='merge',
    properties={
      "format": "'PARQUET'",
      "partitioning": "ARRAY['YEAR(dt)']",
      "location": generate_location(model['config']['schema'], model['name']),
    }
  )
}}

-- «Что сейчас тестируется» — за каждый день и каждый сайт список активных вариаций
-- и их распределение по сессиям. Используется для контрольного дашборда «активные тесты».

with src as (
    select dt, site_id, selected_variation_type, exchange_session_id, campaign_id
    from {{ ref('dm_abt_landing_facts') }}
    where 1=1
      {% if is_incremental() %}
        and dt >= (select dt0 from {{ ref('abt_time_window') }})
        and dt <= date('{{ var("ds") }}')
      {% else %}
        and dt >= date('{{ var("abt_start_date") }}')
        and dt <= date('{{ var("ds") }}')
      {% endif %}
)

select
    dt,
    site_id,
    array_agg(distinct selected_variation_type)         as variations,
    cardinality(array_agg(distinct selected_variation_type)) as variations_count,
    array_agg(distinct campaign_id)                     as campaigns_active,
    count(distinct exchange_session_id)                 as sessions,
    cast(from_iso8601_timestamp('{{ var("data_interval_start") }}') as timestamp(6) with time zone) as orch_data_interval_start,
    current_timestamp(6) as orch_updated_at
from src
group by 1, 2
