-- ST0525 DBS CA1: Review and Comment schema
-- Existing tables (member, member_role, product, sale_order, sale_order_item)
-- are NOT modified.

-- ---------------------------------------------------------------
-- REVIEW
-- One review per member per product (a member may order the same
-- product many times, but reviews the product once; they can edit it).
-- Eligibility (product ordered AND order COMPLETED) is enforced in the
-- create_review function, since it needs to look at other tables.
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS review (
    id           SERIAL PRIMARY KEY,
    member_id    INTEGER NOT NULL
                 REFERENCES member(id) ON DELETE CASCADE,
    product_id   INTEGER NOT NULL
                 REFERENCES product(id) ON DELETE CASCADE,
    rating       SMALLINT NOT NULL,
    review_text  TEXT NOT NULL,
    created_at   TIMESTAMP NOT NULL DEFAULT NOW(),
    updated_at   TIMESTAMP NOT NULL DEFAULT NOW(),

    CONSTRAINT review_rating_range CHECK (rating BETWEEN 1 AND 5),
    CONSTRAINT review_text_not_blank CHECK (length(btrim(review_text)) > 0),
    CONSTRAINT review_one_per_member_product UNIQUE (member_id, product_id)
);

CREATE INDEX IF NOT EXISTS idx_review_product_id ON review(product_id);
CREATE INDEX IF NOT EXISTS idx_review_member_id  ON review(member_id);

-- ---------------------------------------------------------------
-- COMMENT
-- Belongs to exactly one review. parent_comment_id is NULL for a
-- top-level comment and points to another comment for a reply, which
-- gives unlimited nesting.
-- The composite FK (parent_comment_id, review_id) guarantees a reply
-- sits in the SAME review as its parent.
-- Rules enforced in the functions (need cross-table checks):
--   * review author cannot post a top-level comment on own review
--   * review author may reply to others' comments
--   * a member may only delete their own comment
-- Deleting a review or a parent comment cascades to its comments/replies.
-- ---------------------------------------------------------------
CREATE TABLE IF NOT EXISTS comment (
    id                 SERIAL PRIMARY KEY,
    review_id          INTEGER NOT NULL
                       REFERENCES review(id) ON DELETE CASCADE,
    member_id          INTEGER NOT NULL
                       REFERENCES member(id) ON DELETE CASCADE,
    parent_comment_id  INTEGER NULL,
    comment_text       TEXT NOT NULL,
    created_at         TIMESTAMP NOT NULL DEFAULT NOW(),

    CONSTRAINT comment_text_not_blank CHECK (length(btrim(comment_text)) > 0),
    CONSTRAINT comment_not_own_parent CHECK (parent_comment_id IS NULL OR parent_comment_id <> id),
    CONSTRAINT comment_id_review_unique UNIQUE (id, review_id),
    CONSTRAINT comment_parent_same_review
        FOREIGN KEY (parent_comment_id, review_id)
        REFERENCES comment(id, review_id) ON DELETE CASCADE
);

CREATE INDEX IF NOT EXISTS idx_comment_review_id ON comment(review_id);
CREATE INDEX IF NOT EXISTS idx_comment_parent_id ON comment(parent_comment_id);
CREATE INDEX IF NOT EXISTS idx_comment_member_id ON comment(member_id);