{% macro optimize_table() -%}
    {% if model.config.materialized != 'view' %}
        {% set query %}
            ALTER TABLE {{this}} EXECUTE optimize(file_size_threshold  => '{{var('maintenance')['sile_size']}}');
            ALTER TABLE {{this}} EXECUTE expire_snapshots(retention_threshold => '{{var('maintenance')['snapshots']['period']}}');
            ALTER TABLE {{this}} EXECUTE remove_orphan_files(retention_threshold => '{{var('maintenance')['orphan_files']['period']}}');
        {% endset %}
    {% endif %}
    {{ return(query) }}
{%- endmacro %}
