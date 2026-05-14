{% macro generate_location(schema, name, bucket='flocktory-datalake') -%}

    's3a://{{ bucket }}/{{ generate_schema_name( schema | replace('_', '/')) }}/{{ name }}'

{%- endmacro %}
