{{ config(materialized='ephemeral') }}

select
    date('{{ var("ds") }}') - interval '{{ var("abt_lookback_days", 3) }}' day as dt0
