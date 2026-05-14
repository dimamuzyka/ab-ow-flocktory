{{
  config(
    materialized='incremental',
    format='parquet',
    non_null_unique_key=['dt', 'site_id', 'site_session_id', 'landing_id'],
    incremental_strategy='merge',
    properties={
      "format": "'PARQUET'",
      "partitioning": "ARRAY['YEAR(dt)']",
      "location": generate_location(model['config']['schema'], model['name']),
    }
  )
}}

-- Атомарная факт-таблица A/B-funnel: одна строка на (dt, site_id, site_session_id, landing_id)
-- с метками view/click/accept и revenue. Все child-таблицы pre-aggregated по landing_id
-- чтобы не множить revenue join-ом.

with show_base as (
    select
        date(created_at)                as dt,
        site_id,
        selected_variation_type,
        trigger_type,
        campaign_id,
        exchange_session_id,
        session_id,
        site_session_id,
        landing_id
    from {{ source('masterdata_exchange_hourly', 'exchange_show') }}
    where 1=1
      and site_session_id is not null
      and selected_variation_type is not null
      and landing_id is not null
      {% if is_incremental() %}
        and date(created_at) >= (select dt0 from {{ ref('abt_time_window') }})
        and date(created_at) <= date('{{ var("ds") }}')
      {% else %}
        and date(created_at) >= date('{{ var("abt_start_date") }}')
        and date(created_at) <= date('{{ var("ds") }}')
      {% endif %}
    group by 1,2,3,4,5,6,7,8,9
),

views_per_landing as (
    select landing_id, 1 as has_view
    from {{ source('masterdata_exchange_hourly', 'exchange_viewable_only_impressions') }}
    where 1=1
      and landing_id is not null
      {% if is_incremental() %}
        and date(created_at) >= (select dt0 from {{ ref('abt_time_window') }})
        and date(created_at) <= date('{{ var("ds") }}')
      {% else %}
        and date(created_at) >= date('{{ var("abt_start_date") }}')
        and date(created_at) <= date('{{ var("ds") }}')
      {% endif %}
    group by 1
),

clicks_per_landing as (
    select landing_id, 1 as has_click
    from {{ source('masterdata_exchange', 'exchange_click') }}
    where 1=1
      and landing_id is not null
      {% if is_incremental() %}
        and date(created_at) >= (select dt0 from {{ ref('abt_time_window') }})
        and date(created_at) <= date('{{ var("ds") }}')
      {% else %}
        and date(created_at) >= date('{{ var("abt_start_date") }}')
        and date(created_at) <= date('{{ var("ds") }}')
      {% endif %}
    group by 1
),

accepts_per_landing as (
    select
        a.landing_id,
        count(distinct a.uid) as accepts_n,
        sum(a.ecpa)           as est_revenue
    from {{ source('masterdata_exchange_hourly', 'exchange_accept') }} a
    left join {{ source('masterdata_general', 'campaigns') }} cc
           on a.campaign_id = cc.id
    left join {{ source('datamart_ai', 'smart_exchange_fin_metrics_ts') }} fm
           on cc.site_id = fm.site_id
          and a.created_at between fm.valid_from and fm.valid_to
    where 1=1
      and a.landing_id is not null
      {% if is_incremental() %}
        and date(a.created_at) >= (select dt0 from {{ ref('abt_time_window') }})
        and date(a.created_at) <= date('{{ var("ds") }}')
      {% else %}
        and date(a.created_at) >= date('{{ var("abt_start_date") }}')
        and date(a.created_at) <= date('{{ var("ds") }}')
      {% endif %}
    group by 1
),

campaigns_dim as (
    select id as campaign_id, campaign_group_id
    from {{ source('masterdata_general', 'campaigns') }}
)

select
    s.dt,
    s.site_id,
    s.selected_variation_type,
    s.trigger_type,
    s.campaign_id,
    c.campaign_group_id,
    s.exchange_session_id,
    s.session_id,
    s.site_session_id,
    s.landing_id,
    case when v.has_view  = 1 then true else false end as has_view,
    case when cl.has_click = 1 then true else false end as has_click,
    case when coalesce(a.accepts_n, 0) > 0 then true else false end as has_accept,
    coalesce(a.accepts_n, 0)   as accepts_n,
    coalesce(a.est_revenue, 0) as est_revenue,
    cast(from_iso8601_timestamp('{{ var("data_interval_start") }}') as timestamp(6) with time zone) as orch_data_interval_start,
    current_timestamp(6) as orch_updated_at
from show_base s
left join views_per_landing   v  on s.landing_id = v.landing_id
left join clicks_per_landing  cl on s.landing_id = cl.landing_id
left join accepts_per_landing a  on s.landing_id = a.landing_id
left join campaigns_dim       c  on s.campaign_id = c.campaign_id
