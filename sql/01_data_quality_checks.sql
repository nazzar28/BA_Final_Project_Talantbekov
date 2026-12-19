-- =====================================================================
-- 01_data_quality_checks.sql
-- Data checks on the RAW data before cleaning:
--   A. Row counts
--   B. Missing values (NULL, empty text, spaces, "?")
--   C. Duplicate keys
--   D. Broken links between tables (orphans)
--   E. Inconsistent codes
-- Run after 00_load_raw.sql. Results are described in README.md.
-- =====================================================================

-- A. Row counts per table ----------------------------------------------
SELECT 'account'  AS table_name, COUNT(*) AS row_count FROM raw.account
UNION ALL SELECT 'client',   COUNT(*) FROM raw.client
UNION ALL SELECT 'disp',     COUNT(*) FROM raw.disp
UNION ALL SELECT 'order',    COUNT(*) FROM raw."order"
UNION ALL SELECT 'trans',    COUNT(*) FROM raw.trans
UNION ALL SELECT 'loan',     COUNT(*) FROM raw.loan
UNION ALL SELECT 'card',     COUNT(*) FROM raw.card
UNION ALL SELECT 'district', COUNT(*) FROM raw.district;

-- B1. Missing values in the transaction table ------------------------
-- A value counts as "missing" if it is NULL, empty, or only spaces.
SELECT
    COUNT(*)                                                     AS total_rows,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(operation), '') IS NULL)  AS missing_operation,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(k_symbol),  '') IS NULL)  AS missing_k_symbol,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(bank),      '') IS NULL)  AS missing_bank,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(account),   '') IS NULL)  AS missing_partner_account,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(amount),    '') IS NULL)  AS missing_amount,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(balance),   '') IS NULL)  AS missing_balance,
    COUNT(*) FILTER (WHERE NULLIF(TRIM(date),      '') IS NULL)  AS missing_date
FROM raw.trans;

-- B2. Missing values in the other main tables ------------------------
SELECT 'account' AS table_name,
       COUNT(*) FILTER (WHERE NULLIF(TRIM(district_id), '') IS NULL
                           OR NULLIF(TRIM(frequency), '') IS NULL
                           OR NULLIF(TRIM(date), '') IS NULL) AS rows_with_missing
FROM raw.account
UNION ALL
SELECT 'loan',
       COUNT(*) FILTER (WHERE NULLIF(TRIM(amount), '') IS NULL
                           OR NULLIF(TRIM(status), '') IS NULL
                           OR NULLIF(TRIM(date), '') IS NULL)
FROM raw.loan
UNION ALL
SELECT 'client',
       COUNT(*) FILTER (WHERE NULLIF(TRIM(birth_number), '') IS NULL
                           OR NULLIF(TRIM(district_id), '') IS NULL)
FROM raw.client
UNION ALL
SELECT 'order (k_symbol)',
       COUNT(*) FILTER (WHERE NULLIF(TRIM(k_symbol), '') IS NULL)
FROM raw."order";

-- B3. "?" used as a missing value in the district table --------------
SELECT a1 AS district_id, a2 AS district_name, a12 AS unemployment_1995, a15 AS crimes_1995
FROM raw.district
WHERE a12 = '?' OR a15 = '?';

-- C. Duplicate keys (should all return 0) ---------------------------
SELECT 'account_id' AS key_checked, COUNT(*) - COUNT(DISTINCT account_id) AS duplicates FROM raw.account
UNION ALL SELECT 'client_id', COUNT(*) - COUNT(DISTINCT client_id) FROM raw.client
UNION ALL SELECT 'disp_id',   COUNT(*) - COUNT(DISTINCT disp_id)   FROM raw.disp
UNION ALL SELECT 'trans_id',  COUNT(*) - COUNT(DISTINCT trans_id)  FROM raw.trans
UNION ALL SELECT 'loan_id',   COUNT(*) - COUNT(DISTINCT loan_id)   FROM raw.loan
UNION ALL SELECT 'card_id',   COUNT(*) - COUNT(DISTINCT card_id)   FROM raw.card
UNION ALL SELECT 'loan per account (max 1 allowed)', COUNT(*) - COUNT(DISTINCT account_id) FROM raw.loan;

-- C2. Fully duplicated transaction rows (same everything except the id)
SELECT COUNT(*) AS duplicated_transaction_rows
FROM (
    SELECT account_id, date, type, operation, amount, balance, k_symbol, bank, account,
           COUNT(*) AS n
    FROM raw.trans
    GROUP BY account_id, date, type, operation, amount, balance, k_symbol, bank, account
    HAVING COUNT(*) > 1
) d;

-- D. Orphans: child rows whose parent does not exist (should be 0) --
SELECT 'trans -> account' AS link,
       COUNT(*) AS orphans
FROM raw.trans t LEFT JOIN raw.account a ON a.account_id = t.account_id
WHERE a.account_id IS NULL
UNION ALL
SELECT 'loan -> account', COUNT(*)
FROM raw.loan l LEFT JOIN raw.account a ON a.account_id = l.account_id
WHERE a.account_id IS NULL
UNION ALL
SELECT 'disp -> client', COUNT(*)
FROM raw.disp d LEFT JOIN raw.client c ON c.client_id = d.client_id
WHERE c.client_id IS NULL
UNION ALL
SELECT 'card -> disp', COUNT(*)
FROM raw.card c LEFT JOIN raw.disp d ON d.disp_id = c.disp_id
WHERE d.disp_id IS NULL
UNION ALL
SELECT 'account -> district', COUNT(*)
FROM raw.account a LEFT JOIN raw.district di ON di.a1 = a.district_id
WHERE di.a1 IS NULL;

-- E. Inconsistent codes: transaction "type" should be only PRIJEM/VYDAJ
SELECT type, COUNT(*) AS rows
FROM raw.trans
GROUP BY type
ORDER BY rows DESC;
