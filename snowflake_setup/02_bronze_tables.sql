/*
  Bronze layer tables for the Olist warehouse.

  Purpose:
    - Store source data as-is
    - Preserve source column names
    - Minimal type casting only
    - No joins
    - No business transformations
*/

USE ROLE ACCOUNTADMIN;

USE DATABASE OLIST_DB;
USE SCHEMA BRONZE;


-- =========================================================
-- 1. CUSTOMERS
-- Source: olist_customers_dataset.csv
-- Grain: one row per customer_id
-- =========================================================

CREATE TABLE IF NOT EXISTS CUSTOMERS (
    customer_id                 VARCHAR,
    customer_unique_id          VARCHAR,
    customer_zip_code_prefix    VARCHAR(5),
    customer_city               VARCHAR,
    customer_state              VARCHAR
);


-- =========================================================
-- 2. GEOLOCATION
-- Source: olist_geolocation_dataset.csv
-- Grain: one row per source geolocation record
-- Note: zip_code_prefix is NOT unique in the source
-- =========================================================

CREATE TABLE IF NOT EXISTS GEOLOCATION (
    geolocation_zip_code_prefix VARCHAR(5),
    geolocation_lat              NUMBER(10, 8),
    geolocation_lng              NUMBER(11, 8),
    geolocation_city             VARCHAR,
    geolocation_state            VARCHAR(2)
);


-- =========================================================
-- 3. PRODUCTS
-- Source: olist_products_dataset.csv
-- Grain: one row per product_id
-- Note: source uses "lenght" spelling
-- =========================================================

CREATE TABLE IF NOT EXISTS PRODUCTS (
    product_id                    VARCHAR,
    product_category_name         VARCHAR,
    product_name_lenght           NUMBER(38, 0),
    product_description_lenght    NUMBER(38, 0),
    product_photos_qty            NUMBER(38, 0),
    product_weight_g              NUMBER(38, 0),
    product_length_cm             NUMBER(38, 0),
    product_height_cm             NUMBER(38, 0),
    product_width_cm              NUMBER(38, 0)
);


-- =========================================================
-- 4. SELLERS
-- Source: olist_sellers_dataset.csv
-- Grain: one row per seller_id
-- =========================================================

CREATE TABLE IF NOT EXISTS SELLERS (
    seller_id                 VARCHAR,
    seller_zip_code_prefix    VARCHAR(5),
    seller_city               VARCHAR,
    seller_state              VARCHAR(2)
);


-- =========================================================
-- 5. CATEGORY TRANSLATION
-- Source: product_category_name_translation.csv
-- Grain: one row per product_category_name
-- =========================================================

CREATE TABLE IF NOT EXISTS CATEGORY_TRANSLATION (
    product_category_name          VARCHAR,
    product_category_name_english  VARCHAR
);


-- =========================================================
-- 6. ORDERS
-- Source: olist_orders_dataset.csv
-- Grain: one row per order_id
-- =========================================================

CREATE TABLE IF NOT EXISTS ORDERS (
    order_id                           VARCHAR,
    customer_id                        VARCHAR,
    order_status                       VARCHAR,
    order_purchase_timestamp           TIMESTAMP_NTZ,
    order_approved_at                  TIMESTAMP_NTZ,
    order_delivered_carrier_date       TIMESTAMP_NTZ,
    order_delivered_customer_date      TIMESTAMP_NTZ,
    order_estimated_delivery_date      TIMESTAMP_NTZ
);


-- =========================================================
-- 7. ORDER ITEMS
-- Source: olist_order_items_dataset.csv
-- Grain: one row per order_id + order_item_id
-- =========================================================

CREATE TABLE IF NOT EXISTS ORDER_ITEMS (
    order_id              VARCHAR,
    order_item_id         NUMBER(38, 0),
    product_id            VARCHAR,
    seller_id             VARCHAR,
    shipping_limit_date   TIMESTAMP_NTZ,
    price                 NUMBER(18, 2),
    freight_value         NUMBER(18, 2)
);


-- =========================================================
-- 8. ORDER PAYMENTS
-- Source: olist_order_payments_dataset.csv
-- Grain: one row per order_id + payment_sequential
-- =========================================================

CREATE TABLE IF NOT EXISTS ORDER_PAYMENTS (
    order_id               VARCHAR,
    payment_sequential     NUMBER(38, 0),
    payment_type           VARCHAR,
    payment_installments   NUMBER(38, 0),
    payment_value          NUMBER(18, 2)
);


-- =========================================================
-- 9. ORDER REVIEWS
-- Source: olist_order_reviews_dataset.csv
-- Grain: one row per review_id
-- =========================================================

CREATE TABLE IF NOT EXISTS ORDER_REVIEWS (
    review_id                  VARCHAR,
    order_id                   VARCHAR,
    review_score               NUMBER(38, 0),
    review_comment_title       VARCHAR,
    review_comment_message     VARCHAR,
    review_creation_date       TIMESTAMP_NTZ,
    review_answer_timestamp    TIMESTAMP_NTZ
);


-- =========================================================
-- VALIDATION
-- =========================================================

SHOW TABLES IN SCHEMA OLIST_DB.BRONZE;