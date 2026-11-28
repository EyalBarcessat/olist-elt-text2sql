/*
  One-time account setup for the Olist warehouse project.

  Creates:
    - Warehouse
    - Database
    - Bronze / Silver / Gold schemas
    - Bronze internal stage
    - role for ingestion + transformation
    - role for read-only access to the Text-to-SQL application
  Run from ACCOUNTADMIN.
*/

USE ROLE ACCOUNTADMIN;


-- =========================================================
-- COMPUTE
-- =========================================================

CREATE WAREHOUSE IF NOT EXISTS OLIST_WH
    WITH
    WAREHOUSE_SIZE = 'XSMALL'
    AUTO_SUSPEND = 60
    AUTO_RESUME = TRUE;


-- =========================================================
-- DATABASE
-- =========================================================

CREATE DATABASE IF NOT EXISTS OLIST_DB;


-- =========================================================
-- SCHEMAS
-- =========================================================

CREATE SCHEMA IF NOT EXISTS OLIST_DB.BRONZE;
CREATE SCHEMA IF NOT EXISTS OLIST_DB.SILVER;
CREATE SCHEMA IF NOT EXISTS OLIST_DB.GOLD;


-- =========================================================
-- BRONZE INTERNAL STAGE
-- =========================================================

CREATE STAGE IF NOT EXISTS OLIST_DB.BRONZE.OLIST_RAW_STAGE
    FILE_FORMAT = (
        TYPE = CSV
        SKIP_HEADER = 1
        FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    );


-- =========================================================
-- PIPELINE ROLE
-- =========================================================

CREATE ROLE IF NOT EXISTS OLIST_PIPELINE_ROLE
    COMMENT = 'Role for Olist ingestion and dbt transformations';

CREATE ROLE IF NOT EXISTS OLIST_TEXT2SQL_READONLY_ROLE
    COMMENT = 'Read-only role for the Olist Text-to-SQL application';


-- =========================================================
-- WAREHOUSE ACCESS
-- =========================================================

GRANT USAGE
ON WAREHOUSE OLIST_WH
TO ROLE OLIST_PIPELINE_ROLE;


-- =========================================================
-- DATABASE ACCESS
-- =========================================================

GRANT USAGE
ON DATABASE OLIST_DB
TO ROLE OLIST_PIPELINE_ROLE;


-- =========================================================
-- SCHEMA ACCESS
-- =========================================================

GRANT USAGE
ON SCHEMA OLIST_DB.BRONZE
TO ROLE OLIST_PIPELINE_ROLE;

GRANT USAGE
ON SCHEMA OLIST_DB.SILVER
TO ROLE OLIST_PIPELINE_ROLE;

GRANT USAGE
ON SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_PIPELINE_ROLE;


-- =========================================================
-- STAGE ACCESS
-- =========================================================
-- READ  -> LIST / read files from stage
-- WRITE -> PUT files into stage

GRANT READ, WRITE
ON STAGE OLIST_DB.BRONZE.OLIST_RAW_STAGE
TO ROLE OLIST_PIPELINE_ROLE;


-- =========================================================
-- CREATE OBJECTS
-- =========================================================
-- Needed by dbt to create tables/views.

GRANT CREATE TABLE, CREATE VIEW
ON SCHEMA OLIST_DB.BRONZE
TO ROLE OLIST_PIPELINE_ROLE;

GRANT CREATE TABLE, CREATE VIEW
ON SCHEMA OLIST_DB.SILVER
TO ROLE OLIST_PIPELINE_ROLE;

GRANT CREATE TABLE, CREATE VIEW
ON SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_PIPELINE_ROLE;


-- =========================================================
-- EXISTING TABLE ACCESS
-- =========================================================
-- Read Bronze data
-- Modify existing tables when needed by the pipeline/dbt.

GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE
ON ALL TABLES IN SCHEMA OLIST_DB.BRONZE
TO ROLE OLIST_PIPELINE_ROLE;

GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE
ON ALL TABLES IN SCHEMA OLIST_DB.SILVER
TO ROLE OLIST_PIPELINE_ROLE;

GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE
ON ALL TABLES IN SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_PIPELINE_ROLE;


-- =========================================================
-- FUTURE TABLE ACCESS
-- =========================================================

GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE
ON FUTURE TABLES IN SCHEMA OLIST_DB.BRONZE
TO ROLE OLIST_PIPELINE_ROLE;

GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE
ON FUTURE TABLES IN SCHEMA OLIST_DB.SILVER
TO ROLE OLIST_PIPELINE_ROLE;

GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE
ON FUTURE TABLES IN SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_PIPELINE_ROLE;


-- =========================================================
-- EXISTING VIEWS
-- =========================================================

GRANT SELECT
ON ALL VIEWS IN SCHEMA OLIST_DB.BRONZE
TO ROLE OLIST_PIPELINE_ROLE;

GRANT SELECT
ON ALL VIEWS IN SCHEMA OLIST_DB.SILVER
TO ROLE OLIST_PIPELINE_ROLE;

GRANT SELECT
ON ALL VIEWS IN SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_PIPELINE_ROLE;


-- =========================================================
-- FUTURE VIEWS
-- =========================================================

GRANT SELECT
ON FUTURE VIEWS IN SCHEMA OLIST_DB.BRONZE
TO ROLE OLIST_PIPELINE_ROLE;

GRANT SELECT
ON FUTURE VIEWS IN SCHEMA OLIST_DB.SILVER
TO ROLE OLIST_PIPELINE_ROLE;

GRANT SELECT
ON FUTURE VIEWS IN SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_PIPELINE_ROLE;


-- =========================================================
-- TEXT-TO-SQL APPLICATION READ-ONLY ACCESS
-- =========================================================

GRANT USAGE
ON WAREHOUSE OLIST_WH
TO ROLE OLIST_TEXT2SQL_READONLY_ROLE;

GRANT USAGE
ON DATABASE OLIST_DB
TO ROLE OLIST_TEXT2SQL_READONLY_ROLE;

GRANT USAGE
ON SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_TEXT2SQL_READONLY_ROLE;

GRANT SELECT
ON ALL TABLES IN SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_TEXT2SQL_READONLY_ROLE;

GRANT SELECT
ON FUTURE TABLES IN SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_TEXT2SQL_READONLY_ROLE;

GRANT SELECT
ON ALL VIEWS IN SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_TEXT2SQL_READONLY_ROLE;

GRANT SELECT
ON FUTURE VIEWS IN SCHEMA OLIST_DB.GOLD
TO ROLE OLIST_TEXT2SQL_READONLY_ROLE;


-- =========================================================
-- GRANT ROLE TO YOUR USER
-- =========================================================

-- Replace YOUR_USERNAME with your Snowflake username.

GRANT ROLE OLIST_PIPELINE_ROLE
TO USER YOUR_USERNAME;

GRANT ROLE OLIST_TEXT2SQL_READONLY_ROLE
TO USER YOUR_USERNAME;

-- =========================================================
-- VALIDATION
-- =========================================================

SHOW GRANTS TO ROLE OLIST_PIPELINE_ROLE;

SHOW GRANTS TO ROLE OLIST_TEXT2SQL_READONLY_ROLE;