-- =====================================================================
-- 05_summary_report.sql
-- Summary report for management, built only with SQL.
--   Part 1: Executive summary - all KPIs in one table.
--   Part 2: Region scorecard  - one row per region.
-- =====================================================================

-- Part 1. Executive summary ------------------------------------------
WITH loan_kpi AS (
    SELECT
        COUNT(*)                                                  AS loans,
        ROUND(100.0 * COUNT(*) FILTER (WHERE is_bad) / COUNT(*), 1)      AS bad_loan_rate,
        ROUND(100.0 * SUM(amount) FILTER (WHERE is_bad) / SUM(amount), 1) AS money_at_risk
    FROM bank.loan
),
card_kpi AS (
    SELECT ROUND(100.0 * COUNT(DISTINCT d.account_id)
                 / (SELECT COUNT(*) FROM bank.account), 1)       AS card_penetration
    FROM bank.card c JOIN bank.disposition d ON d.disp_id = c.disp_id
),
product_kpi AS (
    SELECT ROUND(100.0 * COUNT(*) FILTER (
               WHERE a.account_id NOT IN (SELECT account_id FROM bank.loan)
                 AND a.account_id NOT IN (SELECT d.account_id FROM bank.disposition d
                                          JOIN bank.card c ON c.disp_id = d.disp_id)
           ) / COUNT(*), 1)                                       AS single_product
    FROM bank.account a
),
balance_kpi AS (
    SELECT ROUND(AVG(avg_balance))                                AS avg_balance
    FROM (SELECT account_id, AVG(balance) AS avg_balance
          FROM bank.transaction
          WHERE trans_date >= DATE '1998-01-01'
          GROUP BY account_id) b
),
base AS (
    SELECT
        (SELECT COUNT(*) FROM bank.client)                        AS clients,
        (SELECT COUNT(*) FROM bank.account)                       AS accounts,
        (SELECT COUNT(*) FROM bank.transaction)                   AS transactions
)
SELECT 1 AS nr, 'Clients'                          AS metric, clients::text          AS value, 'people who can use an account' AS note FROM base
UNION ALL SELECT 2, 'Accounts',                     accounts::text,                   'opened 1993-1997'                 FROM base
UNION ALL SELECT 3, 'Transactions',                 transactions::text,               '1993-1998, after cleaning'        FROM base
UNION ALL SELECT 4, 'Loans',                        loans::text,                      'max 1 loan per account'           FROM loan_kpi
UNION ALL SELECT 5, 'KPI 1 Bad Loan Rate',          bad_loan_rate    || ' %',         'status B or D'                    FROM loan_kpi
UNION ALL SELECT 6, 'KPI 2 Money at Risk',          money_at_risk    || ' %',         'share of loan amount in B or D'   FROM loan_kpi
UNION ALL SELECT 7, 'KPI 3 Card Penetration',       card_penetration || ' %',         'accounts with a credit card'      FROM card_kpi
UNION ALL SELECT 8, 'KPI 4 Single-Product Clients', single_product   || ' %',         'no card and no loan'              FROM product_kpi
UNION ALL SELECT 9, 'KPI 5 Avg Balance per Account', avg_balance     || ' CZK',       'average over 1998'                FROM balance_kpi
ORDER BY nr;


-- Part 2. Region scorecard -------------------------------------------
WITH region_accounts AS (
    SELECT
        d.region,
        COUNT(*)                                     AS accounts,
        ROUND(AVG(d.unemployment_1996), 2)           AS unemployment_1996_pct,
        ROUND(AVG(d.avg_salary))                     AS avg_salary
    FROM bank.account a
    JOIN bank.district d ON d.district_id = a.district_id
    GROUP BY d.region
),
region_cards AS (
    SELECT di.region, COUNT(DISTINCT ds.account_id) AS accounts_with_card
    FROM bank.card        c
    JOIN bank.disposition ds ON ds.disp_id    = c.disp_id
    JOIN bank.account     a  ON a.account_id  = ds.account_id
    JOIN bank.district    di ON di.district_id = a.district_id
    GROUP BY di.region
),
region_loans AS (
    SELECT
        di.region,
        COUNT(*)                                     AS loans,
        SUM(l.amount)                                AS loan_amount,
        COUNT(*) FILTER (WHERE l.is_bad)             AS bad_loans
    FROM bank.loan     l
    JOIN bank.account  a  ON a.account_id   = l.account_id
    JOIN bank.district di ON di.district_id = a.district_id
    GROUP BY di.region
)
SELECT
    ra.region,
    ra.accounts,
    ROUND(100.0 * rc.accounts_with_card / ra.accounts, 1)  AS card_penetration_pct,
    rl.loans,
    rl.loan_amount,
    ROUND(100.0 * rl.bad_loans / rl.loans, 1)              AS bad_loan_rate_pct,
    ra.unemployment_1996_pct,
    ra.avg_salary
FROM region_accounts ra
LEFT JOIN region_cards rc ON rc.region = ra.region
LEFT JOIN region_loans rl ON rl.region = ra.region
ORDER BY bad_loan_rate_pct DESC;
