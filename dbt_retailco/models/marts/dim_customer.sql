-- Reads from the SCD2 snapshot, not staging directly
-- Each version of a customer gets a different surrogate key
-- email and phone are masked in staging, so only the hash and domain come through here
select
    {{ dbt_utils.generate_surrogate_key(['customer_id', 'dbt_scd_id']) }}
                                as customer_sk,
    customer_id,
    customer_name,
    email_hash,
    email_domain,
    phone,
    segment,
    city,
    state,
    is_deleted,
    dbt_valid_from              as valid_from,
    dbt_valid_to                as valid_to,
    -- facts join on this instead of valid_from: the first version is stretched
    -- back in time so orders placed before our first snapshot still find a match
    case
        when row_number() over (partition by customer_id order by dbt_valid_from) = 1
        then '1900-01-01'::timestamptz
        else dbt_valid_from
    end                         as join_valid_from,
    dbt_valid_to is null        as is_current
from {{ ref('snap_customers') }}
