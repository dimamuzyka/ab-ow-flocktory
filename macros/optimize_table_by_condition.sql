{% macro optimize_table_by_condition() -%}
    {% if model.config.materialized != 'view' %}
        {% set query %}
            ALTER TABLE {{this}} EXECUTE expire_snapshots(retention_threshold => '{{var('maintenance')['snapshots']['period']}}');
            ALTER TABLE {{this}} EXECUTE optimize(file_size_threshold  => '{{var('maintenance')['sile_size']}}') {{var('maintenance')['optimize_condition']}};
            ALTER TABLE {{this}} EXECUTE remove_orphan_files(retention_threshold => '{{var('maintenance')['orphan_files']['period']}}');
        {% endset %}
    {% endif %}
    {{ return(query) }}
{%- endmacro %}
