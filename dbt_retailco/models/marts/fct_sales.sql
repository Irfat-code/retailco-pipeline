-- Grain: one row per order line item
-- Customer and product are joined "as of" the order date, not to the current version,
-- so a sale keeps the segment and price that applied when it happened (that's the point of SCD2)
with lines as (
    select
        oi.*,
        o.customer_id,
        o.store_id,
        o.employee_id,
        o.discount_amount                       as order_discount_amount,
        coalesce(o.ordered_at, oi.created_at)   as sold_at
    from {{ ref('stg_order_items') }} oi
    left join {{ ref('stg_orders') }} o
        on o.order_id = oi.order_id
)
select
    {{ dbt_utils.generate_surrogate_key(['l.order_item_id']) }}
                                        as sales_sk,
    l.order_item_id,
    l.order_id,
    to_char(l.sold_at, 'YYYYMMDD')::integer
                                        as date_sk,
    dc.customer_sk,
    dp.product_sk,
    ds.store_sk,
    de.employee_sk,
    l.quantity,
    l.unit_price,
    -- discount_amount is set per order, not per line. Before this it was repeated on
    -- every line, so summing it counted the discount once per line. Now each line gets
    -- its share by gross revenue, and the shares add back up to the order's discount
    round(
        l.order_discount_amount * l.gross_revenue
        / nullif(sum(l.gross_revenue) over (partition by l.order_id), 0)
    , 2)                                as discount_amount,
    l.gross_revenue,
    l.net_revenue
from lines l
left join {{ ref('dim_customer') }} dc
    on dc.customer_id = l.customer_id
    and l.sold_at >= dc.join_valid_from
    and l.sold_at < coalesce(dc.valid_to, '9999-12-31'::timestamptz)
left join {{ ref('dim_product') }} dp
    on dp.product_id = l.product_id
    and l.sold_at >= dp.join_valid_from
    and l.sold_at < coalesce(dp.valid_to, '9999-12-31'::timestamptz)
left join {{ ref('dim_store') }} ds
    on ds.store_id = l.store_id
left join {{ ref('dim_employee') }} de
    on de.employee_id = l.employee_id
