{% macro base_optimize_hook() -%}
    {% if model.config.materialized != 'view' %}
        {% set query %}
            {% set optimize_condition = '' %}
            {% if model.config.flocktory and model.config.flocktory.optimize_condition %}
              {% set optimize_condition = model.config.flocktory.optimize_condition %}
            {% endif %}

            {% if not model.config.flocktory or not model.config.flocktory.optimize_skip %}
              ALTER TABLE {{this}} EXECUTE optimize(file_size_threshold  => '{{var('maintenance')['sile_size']}}') {{ optimize_condition }};
            {% endif %}
            {% if not model.config.flocktory or not model.config.flocktory.expire_snapshots_skip %}
              ALTER TABLE {{this}} EXECUTE expire_snapshots(retention_threshold => '{{var('maintenance')['snapshots']['period']}}');
            {% endif %}
            {% if not model.config.flocktory or not model.config.flocktory.remove_orphan_files_skip %}
              ALTER TABLE {{this}} EXECUTE remove_orphan_files(retention_threshold => '{{var('maintenance')['orphan_files']['period']}}');
            {% endif %}
        {% endset %}
    {% endif %}
    {{ return(query) }}
{%- endmacro %}
