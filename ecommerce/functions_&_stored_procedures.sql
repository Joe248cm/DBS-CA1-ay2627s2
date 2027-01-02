--
-- PostgreSQL database dump
--

\restrict aOj8isTA2CqlcsKlFLmanUUtCo09uh0KQ4fgYOzntziotSNiNccQbKVjPQFcLqy

-- Dumped from database version 18.3
-- Dumped by pg_dump version 18.3

-- Started on 2027-01-02 07:35:57

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- TOC entry 249 (class 1255 OID 289499)
-- Name: create_comment(integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_comment(p_member_id integer, p_review_id integer, p_parent_comment_id integer, p_comment_text text) RETURNS integer
    LANGUAGE plpgsql
    AS $$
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


--
-- TOC entry 248 (class 1255 OID 289390)
-- Name: create_review(integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_review(p_member_id integer, p_product_id integer, p_rating integer, p_review_text text) RETURNS integer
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


--
-- TOC entry 251 (class 1255 OID 289501)
-- Name: delete_comment(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delete_comment(p_member_id integer, p_comment_id integer) RETURNS integer
    LANGUAGE plpgsql
    AS $$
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


--
-- TOC entry 246 (class 1255 OID 289392)
-- Name: delete_review(integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delete_review(p_member_id integer, p_review_id integer) RETURNS void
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


--
-- TOC entry 250 (class 1255 OID 289500)
-- Name: get_comments(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_comments(p_review_id integer) RETURNS TABLE(comment_id integer, review_id integer, parent_comment_id integer, member_id integer, username text, comment_text text, created_at timestamp without time zone, depth integer)
    LANGUAGE plpgsql
    AS $$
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


--
-- TOC entry 247 (class 1255 OID 289393)
-- Name: get_reviews(integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_reviews(p_member_id integer) RETURNS TABLE(review_id integer, product_id integer, product_name character varying, rating smallint, review_text text, last_updated timestamp without time zone)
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


--
-- TOC entry 233 (class 1255 OID 289502)
-- Name: get_sale_order_summary(date, date, text, text, text, text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_sale_order_summary(p_start_date date DEFAULT NULL::date, p_end_date date DEFAULT NULL::date, p_product_type text DEFAULT NULL::text, p_gender text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_age_group text DEFAULT NULL::text, p_group_by text DEFAULT 'none'::text, p_sort_by text DEFAULT 'order_date'::text) RETURNS TABLE(group_label text, order_id integer, order_date timestamp without time zone, customer_name text, gender text, age_group text, product_name text, category text, quantity numeric, unit_price numeric, total_amount numeric, status text, order_count bigint)
    LANGUAGE plpgsql
    AS $$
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


--
-- TOC entry 245 (class 1255 OID 289391)
-- Name: update_review(integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_review(p_member_id integer, p_review_id integer, p_rating integer, p_review_text text) RETURNS void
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


--
-- TOC entry 230 (class 1259 OID 289429)
-- Name: comment; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.comment (
    id integer NOT NULL,
    review_id integer NOT NULL,
    member_id integer NOT NULL,
    parent_comment_id integer,
    comment_text text NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    CONSTRAINT comment_not_own_parent CHECK (((parent_comment_id IS NULL) OR (parent_comment_id <> id))),
    CONSTRAINT comment_text_not_blank CHECK ((length(btrim(comment_text)) > 0))
);


--
-- TOC entry 229 (class 1259 OID 289428)
-- Name: comment_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.comment_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5097 (class 0 OID 0)
-- Dependencies: 229
-- Name: comment_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.comment_id_seq OWNED BY public.comment.id;


--
-- TOC entry 219 (class 1259 OID 289213)
-- Name: member; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member (
    id integer NOT NULL,
    username character varying(50) NOT NULL,
    email character varying(50) NOT NULL,
    dob date NOT NULL,
    password character varying(255) NOT NULL,
    role integer NOT NULL,
    gender character(1) NOT NULL
);


--
-- TOC entry 220 (class 1259 OID 289223)
-- Name: member_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5098 (class 0 OID 0)
-- Dependencies: 220
-- Name: member_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_id_seq OWNED BY public.member.id;


--
-- TOC entry 221 (class 1259 OID 289224)
-- Name: member_role; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.member_role (
    id integer NOT NULL,
    name character varying(25)
);


--
-- TOC entry 222 (class 1259 OID 289228)
-- Name: member_role_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.member_role_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5099 (class 0 OID 0)
-- Dependencies: 222
-- Name: member_role_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.member_role_id_seq OWNED BY public.member_role.id;


--
-- TOC entry 223 (class 1259 OID 289229)
-- Name: product; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.product (
    id integer NOT NULL,
    name character varying(255),
    description text,
    unit_price numeric NOT NULL,
    stock_quantity numeric DEFAULT 0 NOT NULL,
    country character varying(100),
    product_type character varying(50),
    image_url character varying(255) DEFAULT '/images/product.png'::character varying,
    manufactured_on timestamp without time zone
);


--
-- TOC entry 224 (class 1259 OID 289239)
-- Name: product_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.product_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5100 (class 0 OID 0)
-- Dependencies: 224
-- Name: product_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.product_id_seq OWNED BY public.product.id;


--
-- TOC entry 232 (class 1259 OID 289466)
-- Name: review; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.review (
    id integer NOT NULL,
    member_id integer NOT NULL,
    product_id integer NOT NULL,
    rating smallint NOT NULL,
    review_text text NOT NULL,
    created_at timestamp without time zone DEFAULT now() NOT NULL,
    updated_at timestamp without time zone DEFAULT now() NOT NULL,
    CONSTRAINT review_rating_range CHECK (((rating >= 1) AND (rating <= 5))),
    CONSTRAINT review_text_not_blank CHECK ((length(btrim(review_text)) > 0))
);


--
-- TOC entry 231 (class 1259 OID 289465)
-- Name: review_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.review_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5101 (class 0 OID 0)
-- Dependencies: 231
-- Name: review_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.review_id_seq OWNED BY public.review.id;


--
-- TOC entry 225 (class 1259 OID 289240)
-- Name: sale_order; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order (
    id integer NOT NULL,
    member_id integer,
    order_datetime timestamp without time zone NOT NULL,
    status character varying(10)
);


--
-- TOC entry 226 (class 1259 OID 289245)
-- Name: sale_order_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5102 (class 0 OID 0)
-- Dependencies: 226
-- Name: sale_order_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_id_seq OWNED BY public.sale_order.id;


--
-- TOC entry 227 (class 1259 OID 289246)
-- Name: sale_order_item; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sale_order_item (
    id integer NOT NULL,
    sale_order_id integer NOT NULL,
    product_id integer NOT NULL,
    quantity numeric NOT NULL
);


--
-- TOC entry 228 (class 1259 OID 289255)
-- Name: sale_order_item_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.sale_order_item_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- TOC entry 5103 (class 0 OID 0)
-- Dependencies: 228
-- Name: sale_order_item_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.sale_order_item_id_seq OWNED BY public.sale_order_item.id;


--
-- TOC entry 4901 (class 2604 OID 289432)
-- Name: comment id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment ALTER COLUMN id SET DEFAULT nextval('public.comment_id_seq'::regclass);


--
-- TOC entry 4894 (class 2604 OID 289256)
-- Name: member id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member ALTER COLUMN id SET DEFAULT nextval('public.member_id_seq'::regclass);


--
-- TOC entry 4895 (class 2604 OID 289257)
-- Name: member_role id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role ALTER COLUMN id SET DEFAULT nextval('public.member_role_id_seq'::regclass);


--
-- TOC entry 4896 (class 2604 OID 289258)
-- Name: product id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product ALTER COLUMN id SET DEFAULT nextval('public.product_id_seq'::regclass);


--
-- TOC entry 4903 (class 2604 OID 289469)
-- Name: review id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review ALTER COLUMN id SET DEFAULT nextval('public.review_id_seq'::regclass);


--
-- TOC entry 4899 (class 2604 OID 289259)
-- Name: sale_order id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order ALTER COLUMN id SET DEFAULT nextval('public.sale_order_id_seq'::regclass);


--
-- TOC entry 4900 (class 2604 OID 289260)
-- Name: sale_order_item id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item ALTER COLUMN id SET DEFAULT nextval('public.sale_order_item_id_seq'::regclass);


--
-- TOC entry 4925 (class 2606 OID 289446)
-- Name: comment comment_id_review_unique; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_id_review_unique UNIQUE (id, review_id);


--
-- TOC entry 4927 (class 2606 OID 289444)
-- Name: comment comment_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_pkey PRIMARY KEY (id);


--
-- TOC entry 4911 (class 2606 OID 289262)
-- Name: member member_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_email_key UNIQUE (email);


--
-- TOC entry 4913 (class 2606 OID 289264)
-- Name: member member_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_pkey PRIMARY KEY (id);


--
-- TOC entry 4917 (class 2606 OID 289266)
-- Name: member_role member_role_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member_role
    ADD CONSTRAINT member_role_pkey PRIMARY KEY (id);


--
-- TOC entry 4915 (class 2606 OID 289268)
-- Name: member member_username_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT member_username_key UNIQUE (username);


--
-- TOC entry 4919 (class 2606 OID 289270)
-- Name: product product_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product
    ADD CONSTRAINT product_pkey PRIMARY KEY (id);


--
-- TOC entry 4934 (class 2606 OID 289486)
-- Name: review review_one_per_member_product; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_one_per_member_product UNIQUE (member_id, product_id);


--
-- TOC entry 4936 (class 2606 OID 289484)
-- Name: review review_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_pkey PRIMARY KEY (id);


--
-- TOC entry 4923 (class 2606 OID 289272)
-- Name: sale_order_item sale_order_item_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT sale_order_item_pkey PRIMARY KEY (id);


--
-- TOC entry 4921 (class 2606 OID 289274)
-- Name: sale_order sale_order_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT sale_order_pkey PRIMARY KEY (id);


--
-- TOC entry 4928 (class 1259 OID 289464)
-- Name: idx_comment_member_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_comment_member_id ON public.comment USING btree (member_id);


--
-- TOC entry 4929 (class 1259 OID 289463)
-- Name: idx_comment_parent_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_comment_parent_id ON public.comment USING btree (parent_comment_id);


--
-- TOC entry 4930 (class 1259 OID 289462)
-- Name: idx_comment_review_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_comment_review_id ON public.comment USING btree (review_id);


--
-- TOC entry 4931 (class 1259 OID 289498)
-- Name: idx_review_member_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_review_member_id ON public.review USING btree (member_id);


--
-- TOC entry 4932 (class 1259 OID 289497)
-- Name: idx_review_product_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_review_product_id ON public.review USING btree (product_id);


--
-- TOC entry 4941 (class 2606 OID 289452)
-- Name: comment comment_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.member(id) ON DELETE CASCADE;


--
-- TOC entry 4942 (class 2606 OID 289457)
-- Name: comment comment_parent_same_review; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.comment
    ADD CONSTRAINT comment_parent_same_review FOREIGN KEY (parent_comment_id, review_id) REFERENCES public.comment(id, review_id) ON DELETE CASCADE;


--
-- TOC entry 4937 (class 2606 OID 289275)
-- Name: member fk_member_role_id; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.member
    ADD CONSTRAINT fk_member_role_id FOREIGN KEY (role) REFERENCES public.member_role(id);


--
-- TOC entry 4939 (class 2606 OID 289280)
-- Name: sale_order_item fk_sale_order_item_product; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_product FOREIGN KEY (product_id) REFERENCES public.product(id);


--
-- TOC entry 4940 (class 2606 OID 289285)
-- Name: sale_order_item fk_sale_order_item_sale_order; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order_item
    ADD CONSTRAINT fk_sale_order_item_sale_order FOREIGN KEY (sale_order_id) REFERENCES public.sale_order(id);


--
-- TOC entry 4938 (class 2606 OID 289290)
-- Name: sale_order fk_sale_order_member; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sale_order
    ADD CONSTRAINT fk_sale_order_member FOREIGN KEY (member_id) REFERENCES public.member(id);


--
-- TOC entry 4943 (class 2606 OID 289487)
-- Name: review review_member_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_member_id_fkey FOREIGN KEY (member_id) REFERENCES public.member(id) ON DELETE CASCADE;


--
-- TOC entry 4944 (class 2606 OID 289492)
-- Name: review review_product_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.review
    ADD CONSTRAINT review_product_id_fkey FOREIGN KEY (product_id) REFERENCES public.product(id) ON DELETE CASCADE;


-- Completed on 2027-01-02 07:35:58

--
-- PostgreSQL database dump complete
--

\unrestrict aOj8isTA2CqlcsKlFLmanUUtCo09uh0KQ4fgYOzntziotSNiNccQbKVjPQFcLqy

