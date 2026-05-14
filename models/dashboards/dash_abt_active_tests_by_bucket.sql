{{ config(materialized='view') }}

-- «Какие тесты сейчас идут» по бакету. Под Redash:
--   SELECT bucket, dt, count(distinct site_id) as sites, sum(variations_count) as total_variations
--   FROM dash_abt_active_tests_by_bucket
--   WHERE dt = current_date - 1 AND bucket IN ({{ buckets }})
--   GROUP BY 1,2

select
    b.group_id as bucket,
    d.dt,
    d.site_id,
    d.variations,
    d.variations_count,
    d.campaigns_active,
    d.sessions
from {{ ref('der_abt_active_tests') }} d
join {{ ref('abt_tp_buckets_mapping') }} b
  on b.site_id = d.site_id
