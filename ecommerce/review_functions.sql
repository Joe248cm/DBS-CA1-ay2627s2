-- ST0525 DBS CA1: Review functions
-- create_review, update_review, delete_review, get_reviews
-- All validation and access control lives here (not in Node).
-- Errors are raised with RAISE EXCEPTION so the app can show err.message.

-- ---------------------------------------------------------------
-- create_review
-- Rules: member and product must exist; rating 1-5; text not blank;
-- member must have a COMPLETED order containing the product;
-- only one review per member per product.
-- Returns the new review id.
-- ---------------------------------------------------------------
CREATE OR REPLACE FUNCTION create_review(
    p_member_id   INTEGER,
    p_product_id  INTEGER,
    p_rating      INTEGER,
    p_review_text TEXT
) RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_review_id INTEGER;
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    IF p_product_id IS NULL THEN
        RAISE EXCEPTION 'Product Id is required.';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM product WHERE id = p_product_id) THEN
        RAISE EXCEPTION 'Product % does not exist.', p_product_id;
    END IF;

    IF p_rating IS NULL OR p_rating < 1 OR p_rating > 5 THEN
        RAISE EXCEPTION 'Rating must be a whole number from 1 to 5.';
    END IF;

    IF p_review_text IS NULL OR length(btrim(p_review_text)) = 0 THEN
        RAISE EXCEPTION 'Review text cannot be empty.';
    END IF;

    -- Must have ordered the product, and the order must be COMPLETED
        IF NOT EXISTS (
        SELECT 1
        FROM sale_order so
        JOIN sale_order_item soi ON soi.sale_order_id = so.id
        WHERE so.member_id = p_member_id
          AND soi.product_id = p_product_id
          AND so.status = 'COMPLETED'
    ) THEN
        IF EXISTS (
            SELECT 1
            FROM sale_order so
            JOIN sale_order_item soi ON soi.sale_order_id = so.id
            WHERE so.member_id = p_member_id
              AND soi.product_id = p_product_id
              AND so.status = 'PACKING'
        ) THEN
            RAISE EXCEPTION 'Your order for this product is still being packed. You can review it once the order is completed.';
        ELSIF EXISTS (
            SELECT 1
            FROM sale_order so
            JOIN sale_order_item soi ON soi.sale_order_id = so.id
            WHERE so.member_id = p_member_id
              AND soi.product_id = p_product_id
              AND so.status = 'CANCELLED'
        ) THEN
            RAISE EXCEPTION 'Your order for this product was cancelled, so it cannot be reviewed.';
        ELSE
            RAISE EXCEPTION 'You have not purchased this product, so you cannot review it.';
        END IF;
    END IF;

    IF EXISTS (
        SELECT 1 FROM review
        WHERE member_id = p_member_id AND product_id = p_product_id
    ) THEN
        RAISE EXCEPTION 'You have already reviewed this product. Update your existing review instead.';
    END IF;

    INSERT INTO review (member_id, product_id, rating, review_text)
    VALUES (p_member_id, p_product_id, p_rating, btrim(p_review_text))
    RETURNING id INTO v_review_id;

    RETURN v_review_id;

EXCEPTION
    -- Covers a race where two requests pass the check above at once
    WHEN unique_violation THEN
        RAISE EXCEPTION 'You have already reviewed this product. Update your existing review instead.';
END;
$$;

-- ---------------------------------------------------------------
-- update_review
-- Only the review's author may update it. Rating and/or text may be
-- supplied; NULL means "leave unchanged". Refreshes updated_at.
-- ---------------------------------------------------------------
CREATE OR REPLACE FUNCTION update_review(
    p_member_id   INTEGER,
    p_review_id   INTEGER,
    p_rating      INTEGER,
    p_review_text TEXT
) RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner INTEGER;
BEGIN
    IF p_review_id IS NULL THEN
        RAISE EXCEPTION 'Review Id is required.';
    END IF;

    SELECT member_id INTO v_owner FROM review WHERE id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review % does not exist.', p_review_id;
    END IF;

    IF v_owner <> p_member_id THEN
        RAISE EXCEPTION 'You can only update your own reviews.';
    END IF;

    IF p_rating IS NULL AND (p_review_text IS NULL OR length(btrim(p_review_text)) = 0) THEN
        RAISE EXCEPTION 'Provide a new rating or review text to update.';
    END IF;

    IF p_rating IS NOT NULL AND (p_rating < 1 OR p_rating > 5) THEN
        RAISE EXCEPTION 'Rating must be a whole number from 1 to 5.';
    END IF;

    UPDATE review
    SET rating      = COALESCE(p_rating, rating),
        review_text = CASE
                          WHEN p_review_text IS NULL OR length(btrim(p_review_text)) = 0
                          THEN review_text
                          ELSE btrim(p_review_text)
                      END,
        updated_at  = NOW()
    WHERE id = p_review_id;
END;
$$;

-- ---------------------------------------------------------------
-- delete_review
-- Only the author may delete. Comments (and replies) are removed by
-- the ON DELETE CASCADE foreign keys on the comment table.
-- ---------------------------------------------------------------
CREATE OR REPLACE FUNCTION delete_review(
    p_member_id INTEGER,
    p_review_id INTEGER
) RETURNS VOID
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner INTEGER;
BEGIN
    IF p_review_id IS NULL THEN
        RAISE EXCEPTION 'Review Id is required.';
    END IF;

    SELECT member_id INTO v_owner FROM review WHERE id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review % does not exist.', p_review_id;
    END IF;

    IF v_owner <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own reviews.';
    END IF;

    DELETE FROM review WHERE id = p_review_id;
END;
$$;

-- ---------------------------------------------------------------
-- get_reviews
-- All reviews written by the given member, newest review first.
-- ---------------------------------------------------------------
CREATE OR REPLACE FUNCTION get_reviews(p_member_id INTEGER)
RETURNS TABLE (
    review_id    INTEGER,
    product_id   INTEGER,
    product_name VARCHAR,
    rating       SMALLINT,
    review_text  TEXT,
    last_updated TIMESTAMP
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    RETURN QUERY
    SELECT r.id, r.product_id, p.name, r.rating, r.review_text, r.updated_at
    FROM review r
    JOIN product p ON p.id = r.product_id
    WHERE r.member_id = p_member_id
    ORDER BY r.id DESC;
END;
$$;