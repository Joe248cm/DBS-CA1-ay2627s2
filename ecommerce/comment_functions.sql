CREATE OR REPLACE FUNCTION create_comment(
    p_member_id INTEGER, p_review_id INTEGER,
    p_parent_comment_id INTEGER, p_comment_text TEXT
) RETURNS INTEGER
LANGUAGE plpgsql AS $$
DECLARE
    v_review_author INTEGER;
    v_parent_review INTEGER;
    v_comment_id    INTEGER;
BEGIN
    IF p_member_id IS NULL OR NOT EXISTS (SELECT 1 FROM member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    SELECT member_id INTO v_review_author FROM review WHERE id = p_review_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review % does not exist.', p_review_id;
    END IF;

    IF p_comment_text IS NULL OR length(btrim(p_comment_text)) = 0 THEN
        RAISE EXCEPTION 'Comment text cannot be empty.';
    END IF;
    IF length(p_comment_text) > 1000 THEN
        RAISE EXCEPTION 'Comment text cannot be longer than 1000 characters.';
    END IF;

    IF p_parent_comment_id IS NULL THEN
        -- top-level comment
        IF p_member_id = v_review_author THEN
            RAISE EXCEPTION 'You cannot comment on your own review. You can reply to other members'' comments.';
        END IF;
    ELSE
        -- reply
        SELECT review_id INTO v_parent_review FROM comment WHERE id = p_parent_comment_id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'The comment you are replying to does not exist.';
        END IF;
        IF v_parent_review <> p_review_id THEN
            RAISE EXCEPTION 'The comment you are replying to belongs to a different review.';
        END IF;
    END IF;

    INSERT INTO comment (review_id, member_id, parent_comment_id, comment_text)
    VALUES (p_review_id, p_member_id, p_parent_comment_id, btrim(p_comment_text))
    RETURNING id INTO v_comment_id;

    RETURN v_comment_id;
END;
$$;

-- Returns a review's comments as a flattened tree in display order.
-- depth 0 = top-level, 1 = reply, 2 = reply to a reply, and so on.
CREATE OR REPLACE FUNCTION get_comments(p_review_id INTEGER)
RETURNS TABLE (
    comment_id INTEGER, review_id INTEGER, parent_comment_id INTEGER,
    member_id INTEGER, username TEXT, comment_text TEXT,
    created_at TIMESTAMP, depth INTEGER
)
LANGUAGE plpgsql AS $$
#variable_conflict use_column
BEGIN
    IF NOT EXISTS (SELECT 1 FROM review r WHERE r.id = p_review_id) THEN
        RAISE EXCEPTION 'Review % does not exist.', p_review_id;
    END IF;

    RETURN QUERY
    WITH RECURSIVE thread AS (
        SELECT c.id, c.review_id, c.parent_comment_id, c.member_id,
               c.comment_text, c.created_at, 0 AS depth, ARRAY[c.id] AS path
        FROM comment c
        WHERE c.review_id = p_review_id AND c.parent_comment_id IS NULL
        UNION ALL
        SELECT c.id, c.review_id, c.parent_comment_id, c.member_id,
               c.comment_text, c.created_at, t.depth + 1, t.path || c.id
        FROM comment c
        JOIN thread t ON c.parent_comment_id = t.id
    )
    SELECT t.id, t.review_id, t.parent_comment_id, t.member_id,
           m.username::text, t.comment_text, t.created_at, t.depth
    FROM thread t
    JOIN member m ON m.id = t.member_id
    ORDER BY t.path;   -- parent always before its children, siblings oldest first
END;
$$;

-- Returns how many comments were removed (the comment plus all its replies).
CREATE OR REPLACE FUNCTION delete_comment(p_member_id INTEGER, p_comment_id INTEGER)
RETURNS INTEGER
LANGUAGE plpgsql AS $$
DECLARE
    v_owner   INTEGER;
    v_removed INTEGER;
BEGIN
    IF p_comment_id IS NULL THEN
        RAISE EXCEPTION 'Comment Id is required.';
    END IF;

    SELECT member_id INTO v_owner FROM comment WHERE id = p_comment_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment % does not exist.', p_comment_id;
    END IF;
    IF v_owner <> p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own comments.';
    END IF;

    WITH RECURSIVE doomed AS (
        SELECT id FROM comment WHERE id = p_comment_id
        UNION ALL
        SELECT c.id FROM comment c JOIN doomed d ON c.parent_comment_id = d.id
    )
    SELECT count(*) INTO v_removed FROM doomed;

    DELETE FROM comment WHERE id = p_comment_id;   -- ON DELETE CASCADE removes the replies
    RETURN v_removed;
END;
$$;