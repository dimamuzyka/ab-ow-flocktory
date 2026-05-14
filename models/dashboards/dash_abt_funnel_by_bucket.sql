{{ config(materialized='view') }}

-- Готовый view под Redash. В query достаточно:
--   SELECT bucket, dt, selected_variation_type, sum(users), sum(view_users), ...
--   FROM dash_abt_funnel_by_bucket
--   WHERE dt BETWEEN {{ daterange.start }} AND {{ daterange.end }}
--     AND bucket IN ({{ buckets }})
--   GROUP BY 1,2,3

select
    b.group_id as bucket,
    d.dt,
    d.site_id,
    d.selected_variation_type,
    d.users,
    d.sessions,
    d.view_users,
    d.click_users,
    d.accept_users,
    d.accepts_n,
    d.revenue,
    d.view_rate,
    d.click_rate,
    d.accept_rate,
    d.lv
from {{ ref('der_abt_funnel_daily') }} d
join {{ ref('abt_tp_buckets_mapping') }} b
  on b.site_id = d.site_id
