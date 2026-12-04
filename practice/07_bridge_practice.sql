-- 07_bridge_practice.sql : Learning Path topic 7 continued, core practice.
-- One GH 400 order with three fabric tags. Runs in its own schema.
--
--   docker compose exec db psql -U healthtech -d healthtech -f practice/07_bridge_practice.sql

\set ON_ERROR_STOP on
\pset footer off
DROP SCHEMA IF EXISTS practice_bridge CASCADE;
CREATE SCHEMA practice_bridge;
SET search_path TO practice_bridge;

CREATE TABLE orders (order_id integer PRIMARY KEY, order_total numeric(10,2));
CREATE TABLE tags   (tag_id integer PRIMARY KEY, tag text);
CREATE TABLE order_tag_bridge (
  order_id integer, tag_id integer,
  weight   numeric,                       -- share of the order given to this tag
  PRIMARY KEY (order_id, tag_id)
);

INSERT INTO orders VALUES (1041, 400.00);
INSERT INTO tags   VALUES (1, 'kente'), (2, 'cotton'), (3, 'indigo');
INSERT INTO order_tag_bridge VALUES (1041, 1, 1.0/3), (1041, 2, 1.0/3), (1041, 3, 1.0/3);

\echo
\echo ===== WHAT THE JOIN PRODUCES: the order appears once per tag =====
SELECT o.order_id, t.tag, o.order_total
  FROM orders o JOIN order_tag_bridge b USING (order_id) JOIN tags t USING (tag_id);

\echo
\echo ===== WRONG: summing through the join =====
SELECT sum(o.order_total) AS revenue_WRONG
  FROM orders o JOIN order_tag_bridge b USING (order_id);

\echo
\echo ===== WAY 1: filter through the bridge, sum the orders themselves =====
SELECT sum(o.order_total) AS revenue_from_orders_tagged_kente
  FROM orders o
 WHERE EXISTS (SELECT 1 FROM order_tag_bridge b JOIN tags t USING (tag_id)
                WHERE b.order_id = o.order_id AND t.tag = 'kente');

\echo
\echo ===== WAY 2: weighted allocation (a business decision: one third each) =====
SELECT t.tag, round(sum(o.order_total * b.weight), 2) AS allocated_revenue
  FROM orders o JOIN order_tag_bridge b USING (order_id) JOIN tags t USING (tag_id)
 GROUP BY t.tag ORDER BY t.tag;
SELECT round(sum(o.order_total * b.weight), 2) AS allocated_total
  FROM orders o JOIN order_tag_bridge b USING (order_id);

\echo
\echo ===== WAY 3: count combinations, no money involved =====
SELECT t1.tag AS tag_a, t2.tag AS tag_b, count(*) AS orders_with_both
  FROM order_tag_bridge b1
  JOIN order_tag_bridge b2 ON b2.order_id = b1.order_id AND b2.tag_id > b1.tag_id
  JOIN tags t1 ON t1.tag_id = b1.tag_id
  JOIN tags t2 ON t2.tag_id = b2.tag_id
 GROUP BY t1.tag, t2.tag ORDER BY 1, 2;
