# abt-dbt-sandbox

Песочница для проектирования dbt-витрин под A/B-тесты Flocktory.
Цель: спроектировать и пощупать структуру моделей локально, потом перенести
SQL-файлы в основной проект `plt-airflow-yandex/dags/dbt/flocktory/models/exp_platform/`
и обвязать Airflow-DAG-ами.

## Слои

```
seed:   abt_tp_buckets_mapping        — 6 групп сайтов (TP-бакетов)

datamart (incremental, partitioned by YEAR(dt)):
  dm_abt_landing_facts                — одна строка на landing с view/click/accept/revenue
  dm_user_first_visit                 — first_visit_at на site_session_id (cohort base)

ephemeral:
  abt_time_window                     — окно перерасчёта (ds - abt_lookback_days)

derivative (incremental, partitioned by YEAR(dt)):
  der_abt_funnel_daily                — (dt, site_id, variation)
  der_abt_funnel_cohort_daily         — + new/old cohort
  der_abt_active_tests                — (dt, site_id) → активные варианты

dashboard (view):
  dash_abt_funnel_by_bucket           — JOIN tp_buckets_mapping
  dash_abt_funnel_cohort_by_bucket
  dash_abt_active_tests_by_bucket
```

## Граф зависимостей

```
sources (yc_hive.masterdata_exchange*, masterdata_general.campaigns, datamart_ai.smart_exchange_fin_metrics_ts)
   │
   ├──> dm_abt_landing_facts ───┬──> der_abt_funnel_daily         ──> dash_abt_funnel_by_bucket
   │                            ├──> der_abt_active_tests         ──> dash_abt_active_tests_by_bucket
   │                            └──> der_abt_funnel_cohort_daily  ──> dash_abt_funnel_cohort_by_bucket
   │                                          ▲
   └──> dm_user_first_visit ─────────────────-┘

abt_tp_buckets_mapping (seed) ──> все dashboards/*
```

## Локальный запуск (когда дойдут руки)

```bash
python -m venv .venv && source .venv/bin/activate
pip install dbt-trino==1.8.*  # версия должна совпадать с продом

export DBT_HOST=...
export DBT_PORT=443
export DBT_USER=...
export DBT_PASSWORD=...

dbt deps --profiles-dir .
dbt seed --profiles-dir . --select abt_tp_buckets_mapping
dbt run  --profiles-dir . --select dm_abt_landing_facts --vars '{ds: "2026-05-13", data_interval_start: "2026-05-13T00:00:00Z"}'
```

При первом запуске модель собирается с `var("abt_start_date")` (full-refresh).
На последующих запусках — окно `ds - abt_lookback_days` (по умолчанию 3 дня).

## Открытые вопросы (нужно подтвердить до миграции в основной репо)

1. **`exchange_click_v3` vs `v4`.** В source.yml основного проекта declared `exchange_click_v4`,
   в прежних query из Jupyter — `_v3`. Используем v4 через `source('masterdata_exchange', 'exchange_click')`.
2. **Окно lookback.** По умолчанию `abt_lookback_days = 3`. Сверить с реальным SLA late-arrival.
3. **History start.** `abt_start_date = '2024-01-01'`. Если нужно глубже — поменять.
4. **Trigger filter `rechoice_button`.** Хранится в `dm_abt_landing_facts.trigger_type`,
   фильтр в dashboards через `var("abt_exclude_rechoice_button", true)`.
5. **Cohort definition.** `new` = `first_visit_dt >= dt`, `old` = `first_visit_dt < dt`.
   Сверить с логикой Jupyter-ноутбука.
6. **`abt_tp_buckets_mapping`.** Сейчас seed-stub. Реальный CSV (6 групп × site_id) надо
   импортировать из `yc_hive.temp.tp_buckets_mapping`.

## Миграция в основной репо

Когда модели согласованы — копируем `models/**/*.sql` и `seeds/*.csv` в
`plt-airflow-yandex/dags/dbt/flocktory/models/exp_platform/` и
`.../seeds/exp_platform/`, добавляем Airflow DAG-и по образцу
`datamart_experiment_metrics.py` / `derivative_exp_platform_abt_campaigns.py`.
Структура каталогов уже совпадает.
