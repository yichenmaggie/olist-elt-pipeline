{% macro generate_schema_name(custom_schema_name, node) -%}
    {#- Use the custom schema as-is if set; otherwise fall back to target schema -#}
    {%- if custom_schema_name is none -%}
        {{ target.schema }}
    {%- else -%}
        {{ custom_schema_name | trim | upper }}
    {%- endif -%}
{%- endmacro %}
