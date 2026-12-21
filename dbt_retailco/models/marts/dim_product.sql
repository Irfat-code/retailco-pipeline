-- Reads from the SCD2 snapshot so price history is preserved
select
    {{ dbt_utils.generate_surrogate_key(['product_id', 'dbt_scd_id']) }}
                                as product_sk,
    product_id,
    product_name,
    category,
    sub_category,
    brand,
    supplier,
    price,
    cost,
    is_deleted,
    dbt_valid_from              as valid_from,
    dbt_valid_to                as valid_to,
    -- same trick as dim_customer: first version covers everything before it
    case
        when row_number() over (partition by product_id order by dbt_valid_from) = 1
        then '1900-01-01'::timestamptz
        else dbt_valid_from
    end                         as join_valid_from,
    dbt_valid_to is null        as is_current
from {{ ref('snap_products') }}
