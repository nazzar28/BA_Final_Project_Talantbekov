-- =====================================================================
-- 02_clean_model.sql
-- Builds the clean data model (schema "bank") from the raw tables.
-- Cleaning steps:
--   1. Correct data types (dates, numbers) instead of text
--   2. YYMMDD dates  ->  real DATE values
--   3. Czech codes   ->  English labels (e.g. PRIJEM -> credit)
--   4. Fix inconsistent code: transaction type VYBER -> debit
--   5. Empty strings / spaces / "?"  ->  NULL
--   6. Client birth_number -> birth_date + gender
--      (for women the month is stored +50, e.g. 706213 = 1970-12-13, F)
--   7. Label interest credits that have no operation code
--   8. Remove one exact duplicate transaction (0.00 interest, same day)
--   9. Primary keys and foreign keys between all 8 tables
-- =====================================================================
DROP SCHEMA IF EXISTS bank CASCADE;
CREATE SCHEMA bank;

-- helper: YYMMDD text -> DATE (all dates in this bank are 19xx)
CREATE OR REPLACE FUNCTION bank.yymmdd_to_date(v text) RETURNS date
LANGUAGE sql IMMUTABLE AS
$$ SELECT to_date('19' || left(trim(v), 6), 'YYYYMMDD') $$;

-- 1. district (77 districts) ------------------------------------------
CREATE TABLE bank.district (
    district_id          int PRIMARY KEY,
    district_name        text NOT NULL,
    region               text NOT NULL,
    inhabitants          int,
    cities               int,
    urban_ratio_pct      numeric(5,1),
    avg_salary           int,
    unemployment_1995    numeric(5,2),
    unemployment_1996    numeric(5,2),
    entrepreneurs_per_1000 int,
    crimes_1995          int,
    crimes_1996          int
);
INSERT INTO bank.district
SELECT a1::int, a2, a3, a4::int, a9::int, a10::numeric, a11::int,
       NULLIF(a12, '?')::numeric, a13::numeric, a14::int,
       NULLIF(a15, '?')::int, a16::int
FROM raw.district;

-- 2. account (4,500 accounts) -----------------------------------------
CREATE TABLE bank.account (
    account_id      int PRIMARY KEY,
    district_id     int NOT NULL REFERENCES bank.district,
    statement_freq  text NOT NULL,          -- monthly / weekly / after_transaction
    open_date       date NOT NULL
);
INSERT INTO bank.account
SELECT account_id::int,
       district_id::int,
       CASE frequency
            WHEN 'POPLATEK MESICNE'   THEN 'monthly'
            WHEN 'POPLATEK TYDNE'     THEN 'weekly'
            WHEN 'POPLATEK PO OBRATU' THEN 'after_transaction'
       END,
       bank.yymmdd_to_date(date)
FROM raw.account;

-- 3. client (5,369 clients) -------------------------------------------
CREATE TABLE bank.client (
    client_id    int PRIMARY KEY,
    gender       char(1) NOT NULL,          -- M / F
    birth_date   date NOT NULL,
    district_id  int NOT NULL REFERENCES bank.district
);
INSERT INTO bank.client
SELECT client_id::int,
       CASE WHEN substr(birth_number, 3, 2)::int > 50 THEN 'F' ELSE 'M' END,
       make_date(1900 + substr(birth_number, 1, 2)::int,
                 substr(birth_number, 3, 2)::int
                   - CASE WHEN substr(birth_number, 3, 2)::int > 50 THEN 50 ELSE 0 END,
                 substr(birth_number, 5, 2)::int),
       district_id::int
FROM raw.client;

-- 4. disposition: who can use which account (5,369 rows) ---------------
CREATE TABLE bank.disposition (
    disp_id     int PRIMARY KEY,
    client_id   int NOT NULL REFERENCES bank.client,
    account_id  int NOT NULL REFERENCES bank.account,
    disp_type   text NOT NULL               -- owner / user
);
INSERT INTO bank.disposition
SELECT disp_id::int, client_id::int, account_id::int,
       CASE type WHEN 'OWNER' THEN 'owner' ELSE 'user' END
FROM raw.disp;

-- 5. card (892 cards) -------------------------------------------------
CREATE TABLE bank.card (
    card_id      int PRIMARY KEY,
    disp_id      int NOT NULL REFERENCES bank.disposition,
    card_type    text NOT NULL,             -- junior / classic / gold
    issued_date  date NOT NULL
);
INSERT INTO bank.card
SELECT card_id::int, disp_id::int, type, bank.yymmdd_to_date(issued)
FROM raw.card;

-- 6. loan (682 loans, max 1 per account) --------------------------------
CREATE TABLE bank.loan (
    loan_id          int PRIMARY KEY,
    account_id       int NOT NULL UNIQUE REFERENCES bank.account,
    loan_date        date NOT NULL,
    amount           numeric(12,2) NOT NULL,
    duration_months  int NOT NULL,
    monthly_payment  numeric(12,2) NOT NULL,
    status           char(1) NOT NULL,       -- A, B, C, D
    status_desc      text NOT NULL,
    is_finished      boolean NOT NULL,       -- A, B = contract finished
    is_bad           boolean NOT NULL        -- B, D = not paid / in debt
);
INSERT INTO bank.loan
SELECT loan_id::int, account_id::int, bank.yymmdd_to_date(date),
       amount::numeric, duration::int, payments::numeric, status,
       CASE status
            WHEN 'A' THEN 'finished - paid'
            WHEN 'B' THEN 'finished - not paid'
            WHEN 'C' THEN 'running - OK'
            WHEN 'D' THEN 'running - client in debt'
       END,
       status IN ('A', 'B'),
       status IN ('B', 'D')
FROM raw.loan;

-- 7. permanent orders (6,471 standing payment orders) -------------------
CREATE TABLE bank.permanent_order (
    order_id        int PRIMARY KEY,
    account_id      int NOT NULL REFERENCES bank.account,
    bank_to         text,
    account_to      text,
    amount          numeric(12,2) NOT NULL,
    purpose         text                     -- household / insurance / loan_payment / leasing / NULL
);
INSERT INTO bank.permanent_order
SELECT order_id::int, account_id::int, bank_to, account_to, amount::numeric,
       CASE TRIM(k_symbol)
            WHEN 'SIPO'     THEN 'household'
            WHEN 'POJISTNE' THEN 'insurance'
            WHEN 'UVER'     THEN 'loan_payment'
            WHEN 'LEASING'  THEN 'leasing'
       END
FROM raw."order";

-- 8. transactions (1,056,319 after removing 1 duplicate) -----------------
CREATE TABLE bank.transaction (
    trans_id         int PRIMARY KEY,
    account_id       int NOT NULL REFERENCES bank.account,
    trans_date       date NOT NULL,
    direction        text NOT NULL,          -- credit (money in) / debit (money out)
    operation        text,                   -- cash_deposit, cash_withdrawal, card_withdrawal, transfer_in, transfer_out
    amount           numeric(12,2) NOT NULL,
    balance          numeric(12,2) NOT NULL, -- balance after the transaction
    purpose          text,                   -- household, pension, interest, penalty_interest, ...
    partner_bank     text,
    partner_account  text
);
INSERT INTO bank.transaction
SELECT trans_id::int,
       account_id::int,
       bank.yymmdd_to_date(date),
       CASE type WHEN 'PRIJEM' THEN 'credit' ELSE 'debit' END,   -- VYDAJ and VYBER are both money out
       CASE NULLIF(TRIM(operation), '')
            WHEN 'VKLAD'          THEN 'cash_deposit'
            WHEN 'VYBER'          THEN 'cash_withdrawal'
            WHEN 'VYBER KARTOU'   THEN 'card_withdrawal'
            WHEN 'PREVOD Z UCTU'  THEN 'transfer_in'
            WHEN 'PREVOD NA UCET' THEN 'transfer_out'
       END,
       amount::numeric,
       balance::numeric,
       CASE NULLIF(TRIM(k_symbol), '')
            WHEN 'SIPO'        THEN 'household'
            WHEN 'DUCHOD'      THEN 'pension'
            WHEN 'UROK'        THEN 'interest'
            WHEN 'SANKC. UROK' THEN 'penalty_interest'
            WHEN 'POJISTNE'    THEN 'insurance'
            WHEN 'SLUZBY'      THEN 'statement_fee'
            WHEN 'UVER'        THEN 'loan_payment'
       END,
       NULLIF(TRIM(bank), ''),
       NULLIF(TRIM(account), '')
FROM (
    -- keep only the first row of exact duplicates
    SELECT *, ROW_NUMBER() OVER (
                PARTITION BY account_id, date, type, operation, amount, balance, k_symbol, bank, account
                ORDER BY trans_id::int) AS rn
    FROM raw.trans
) t
WHERE rn = 1;

-- interest credits have no operation code in the source: label them
UPDATE bank.transaction
SET operation = 'interest_credit'
WHERE operation IS NULL AND purpose = 'interest';

CREATE INDEX ix_trans_account_date ON bank.transaction (account_id, trans_date);

-- Final check: row counts after cleaning -------------------------------
SELECT 'district' AS table_name, COUNT(*) FROM bank.district
UNION ALL SELECT 'account',         COUNT(*) FROM bank.account
UNION ALL SELECT 'client',          COUNT(*) FROM bank.client
UNION ALL SELECT 'disposition',     COUNT(*) FROM bank.disposition
UNION ALL SELECT 'card',            COUNT(*) FROM bank.card
UNION ALL SELECT 'loan',            COUNT(*) FROM bank.loan
UNION ALL SELECT 'permanent_order', COUNT(*) FROM bank.permanent_order
UNION ALL SELECT 'transaction',     COUNT(*) FROM bank.transaction;
