-- =====================================================================
-- 00_load_raw.sql
-- Creates the raw (staging) tables exactly as they come in the
-- PKDD'99 Berka files. All columns are TEXT on purpose: we load the
-- data "as is" and clean it in 01_clean_model.sql.
-- =====================================================================
DROP SCHEMA IF EXISTS raw CASCADE;
CREATE SCHEMA raw;

CREATE TABLE raw.account  (account_id text, district_id text, frequency text, date text);
CREATE TABLE raw.client   (client_id text, birth_number text, district_id text);
CREATE TABLE raw.disp     (disp_id text, client_id text, account_id text, type text);
CREATE TABLE raw."order"  (order_id text, account_id text, bank_to text, account_to text, amount text, k_symbol text);
CREATE TABLE raw.trans    (trans_id text, account_id text, date text, type text, operation text,
                           amount text, balance text, k_symbol text, bank text, account text);
CREATE TABLE raw.loan     (loan_id text, account_id text, date text, amount text, duration text, payments text, status text);
CREATE TABLE raw.card     (card_id text, disp_id text, type text, issued text);
CREATE TABLE raw.district (a1 text, a2 text, a3 text, a4 text, a5 text, a6 text, a7 text, a8 text,
                           a9 text, a10 text, a11 text, a12 text, a13 text, a14 text, a15 text, a16 text);

-- Load the 8 files. Run this script from psql (SQL Shell) with the
-- project folder as the current folder, e.g.:
--   \cd 'C:/Users/user/Downloads/BA_Final_Project_Talantbekov'
--   \i sql/00_load_raw.sql
-- (\copy reads the files from your computer, so no server rights are needed.)
\copy raw.account  FROM 'data/account.asc'  WITH (FORMAT csv, DELIMITER ';', HEADER true, QUOTE '"')
\copy raw.client   FROM 'data/client.asc'   WITH (FORMAT csv, DELIMITER ';', HEADER true, QUOTE '"')
\copy raw.disp     FROM 'data/disp.asc'     WITH (FORMAT csv, DELIMITER ';', HEADER true, QUOTE '"')
\copy raw."order"  FROM 'data/order.asc'    WITH (FORMAT csv, DELIMITER ';', HEADER true, QUOTE '"')
-- trans.asc is split into 3 parts (each under 25 MB), each with a header row
\copy raw.trans    FROM 'data/trans_part00.asc' WITH (FORMAT csv, DELIMITER ';', HEADER true, QUOTE '"')
\copy raw.trans    FROM 'data/trans_part01.asc' WITH (FORMAT csv, DELIMITER ';', HEADER true, QUOTE '"')
\copy raw.trans    FROM 'data/trans_part02.asc' WITH (FORMAT csv, DELIMITER ';', HEADER true, QUOTE '"')
\copy raw.loan     FROM 'data/loan.asc'     WITH (FORMAT csv, DELIMITER ';', HEADER true, QUOTE '"')
\copy raw.card     FROM 'data/card.asc'     WITH (FORMAT csv, DELIMITER ';', HEADER true, QUOTE '"')
\copy raw.district FROM 'data/district.asc' WITH (FORMAT csv, DELIMITER ';', HEADER true, QUOTE '"')
