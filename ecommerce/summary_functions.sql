CREATE OR REPLACE FUNCTION get_sale_order_summary(
    p_start_date   DATE DEFAULT NULL,
    p_end_date     DATE DEFAULT NULL,
    p_product_type TEXT DEFAULT NULL,
    p_gender       TEXT DEFAULT NULL,
    p_status       TEXT DEFAULT NULL,
    p_age_group    TEXT DEFAULT NULL,
    p_group_by     TEXT DEFAULT 'none',
    p_sort_by      TEXT DEFAULT 'order_date'
)
RETURNS TABLE (
    group_label   TEXT,
    order_id      INTEGER,
    order_date    TIMESTAMP,
    customer_name TEXT,
    gender        TEXT,
    age_group     TEXT,
    product_name  TEXT,
    category      TEXT,
    quantity      NUMERIC,
    unit_price    NUMERIC,
    total_amount  NUMERIC,
    status        TEXT,
    order_count   BIGINT
)
LANGUAGE plpgsql AS $$
#variable_conflict use_column
BEGIN
    IF p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Start date cannot be after end date.';
    END IF;
    IF p_gender IS NOT NULL AND p_gender NOT IN ('M', 'F') THEN
        RAISE EXCEPTION 'Gender must be M or F.';
    END IF;
    IF p_status IS NOT NULL AND p_status NOT IN ('COMPLETED', 'PACKING', 'CANCELLED') THEN
        RAISE EXCEPTION 'Invalid order status: %', p_status;
    END IF;
    IF p_age_group IS NOT NULL
       AND p_age_group NOT IN ('Under 20', '20-29', '30-39', '40 and above', 'Unknown') THEN
        RAISE EXCEPTION 'Invalid age group: %', p_age_group;
    END IF;
    IF p_group_by IS NULL
       OR p_group_by NOT IN ('none', 'product', 'category', 'gender', 'age_group', 'customer') THEN
        RAISE EXCEPTION 'Invalid group option: %', p_group_by;
    END IF;
    IF p_sort_by IS NULL
       OR p_sort_by NOT IN ('order_date', 'total_amount', 'customer_name', 'status', 'order_count') THEN
        RAISE EXCEPTION 'Invalid sort option: %', p_sort_by;
    END IF;

    RETURN QUERY
    WITH base AS (
        -- join member, sale_order, sale_order_item and product
        SELECT so.id                         AS order_id,
               so.order_datetime             AS order_date,
               m.username::text              AS customer_name,
               m.gender::text                AS gender,
               CASE WHEN m.dob IS NULL THEN 'Unknown'
                    WHEN date_part('year', age(m.dob)) < 20 THEN 'Under 20'
                    WHEN date_part('year', age(m.dob)) < 30 THEN '20-29'
                    WHEN date_part('year', age(m.dob)) < 40 THEN '30-39'
                    ELSE '40 and above' END  AS age_group,
               p.name::text                  AS product_name,
               p.product_type::text          AS category,
               soi.quantity                  AS quantity,
               p.unit_price                  AS unit_price,
               soi.quantity * p.unit_price   AS total_amount,
               so.status::text               AS status
        FROM sale_order so
        JOIN member m            ON m.id = so.member_id
        JOIN sale_order_item soi ON soi.sale_order_id = so.id
        JOIN product p           ON p.id = soi.product_id
    ),
    filtered AS (
        SELECT b.*
        FROM base b
        WHERE (p_start_date   IS NULL OR b.order_date >= p_start_date)
          AND (p_end_date     IS NULL OR b.order_date <  p_end_date + 1)
          AND (p_product_type IS NULL OR b.category  = p_product_type)
          AND (p_gender       IS NULL OR b.gender    = p_gender)
          AND (p_status       IS NULL OR b.status    = p_status)
          AND (p_age_group    IS NULL OR b.age_group = p_age_group)
    ),
    grouped AS (
        SELECT x.label,
               count(DISTINCT x.order_id) AS cnt,
               sum(x.quantity)            AS qty,
               sum(x.total_amount)        AS amt
        FROM (
            SELECT CASE p_group_by
                       WHEN 'product'   THEN f.product_name
                       WHEN 'category'  THEN f.category
                       WHEN 'gender'    THEN f.gender
                       WHEN 'age_group' THEN f.age_group
                       WHEN 'customer'  THEN f.customer_name
                   END AS label,
                   f.order_id, f.quantity, f.total_amount
            FROM filtered f
            WHERE p_group_by <> 'none'
        ) x
        GROUP BY x.label
    )
    SELECT u.*
    FROM (
        SELECT NULL::text AS group_label, d.order_id, d.order_date, d.customer_name, d.gender,
               d.age_group, d.product_name, d.category, d.quantity, d.unit_price,
               d.total_amount, d.status, NULL::bigint AS order_count
        FROM filtered d
        WHERE p_group_by = 'none'
        UNION ALL
        SELECT g.label, NULL::int, NULL::timestamp, NULL::text, NULL::text,
               NULL::text, NULL::text, NULL::text, g.qty, NULL::numeric,
               g.amt, NULL::text, g.cnt
        FROM grouped g
    ) u
    ORDER BY
        CASE WHEN p_group_by = 'none' AND p_sort_by = 'order_date'     THEN u.order_date END DESC,
        CASE WHEN p_group_by = 'none' AND p_sort_by = 'customer_name'  THEN u.customer_name END ASC,
        CASE WHEN p_group_by = 'none' AND p_sort_by = 'status'         THEN u.status END ASC,
        CASE WHEN p_sort_by = 'total_amount'                           THEN u.total_amount END DESC,
        CASE WHEN p_group_by <> 'none' AND p_sort_by = 'order_count'   THEN u.order_count END DESC,
        CASE WHEN p_group_by <> 'none' AND p_sort_by = 'customer_name' THEN u.group_label END ASC,
        u.order_date DESC NULLS LAST, u.order_id, u.product_name,
        u.total_amount DESC, u.group_label;
END;
$$;