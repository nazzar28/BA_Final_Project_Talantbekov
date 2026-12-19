-- =====================================================================
-- 04_kpis.sql
-- 5 key performance indicators (KPIs) for the bank's management.
-- Each KPI is one query with its definition in the comment.
-- =====================================================================

-- KPI 1. Bad Loan Rate (%)
-- Share of loans that are not paid back (status B) or are in debt now
-- (status D). Shows how much of our lending goes wrong. Lower is better.
SELECT
    COUNT(*)                                              AS all_loans,
    COUNT(*) FILTER (WHERE is_bad)                        AS bad_loans,
    ROUND(100.0 * COUNT(*) FILTER (WHERE is_bad) / COUNT(*), 1) AS bad_loan_rate_pct
FROM bank.loan;

-- KPI 2. Money at Risk (%)
-- Share of the total loan amount that sits in bad loans (B + D).
-- KPI 1 counts loans; KPI 2 counts money, so it shows if bad loans
-- are the big ones. Lower is better.
SELECT
    SUM(amount)                                           AS total_loan_amount,
    SUM(amount) FILTER (WHERE is_bad)                     AS bad_loan_amount,
    ROUND(100.0 * SUM(amount) FILTER (WHERE is_bad) / SUM(amount), 1) AS money_at_risk_pct
FROM bank.loan;

-- KPI 3. Card Penetration Rate (%)
-- Share of accounts that have at least one credit card.
-- Shows how well we sell cards to our clients. Higher is better.
SELECT
    (SELECT COUNT(*) FROM bank.account)                   AS all_accounts,
    COUNT(DISTINCT d.account_id)                          AS accounts_with_card,
    ROUND(100.0 * COUNT(DISTINCT d.account_id)
                / (SELECT COUNT(*) FROM bank.account), 1) AS card_penetration_pct
FROM bank.card        c
JOIN bank.disposition d ON d.disp_id = c.disp_id;

-- KPI 4. Single-Product Clients (%)
-- Share of accounts with only the basic account: no card and no loan.
-- These clients are easy to lose and are the main cross-sell target.
-- Lower is better.
WITH products AS (
    SELECT
        a.account_id,
        EXISTS (SELECT 1 FROM bank.disposition d JOIN bank.card c ON c.disp_id = d.disp_id
                WHERE d.account_id = a.account_id)        AS has_card,
        EXISTS (SELECT 1 FROM bank.loan l
                WHERE l.account_id = a.account_id)        AS has_loan
    FROM bank.account a
)
SELECT
    COUNT(*)                                              AS all_accounts,
    COUNT(*) FILTER (WHERE NOT has_card AND NOT has_loan) AS account_only,
    ROUND(100.0 * COUNT(*) FILTER (WHERE NOT has_card AND NOT has_loan) / COUNT(*), 1)
                                                          AS single_product_pct
FROM products;

-- KPI 5. Average Balance per Account, 1998 (CZK)
-- For every account: the average balance after its 1998 transactions;
-- then the average over all accounts. Shows how much money clients keep
-- with us. Higher is better.
WITH account_balance AS (
    SELECT account_id, AVG(balance) AS avg_balance
    FROM bank.transaction
    WHERE trans_date BETWEEN DATE '1998-01-01' AND DATE '1998-12-31'
    GROUP BY account_id
)
SELECT
    COUNT(*)                     AS active_accounts_1998,
    ROUND(AVG(avg_balance))      AS avg_balance_per_account_czk
FROM account_balance;
