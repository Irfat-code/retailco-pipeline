-- fct_sales splits each order's discount across its lines.
-- The lines of an order should add back up to the order's discount (allowing a few kobo for rounding)
select
    s.order_id,
    o.discount_amount               as order_discount,
    sum(s.discount_amount)          as line_discounts
from {{ ref('fct_sales') }} s
join {{ ref('stg_orders') }} o
    on o.order_id = s.order_id
group by s.order_id, o.discount_amount
having abs(coalesce(sum(s.discount_amount), 0) - coalesce(o.discount_amount, 0)) > 0.05
