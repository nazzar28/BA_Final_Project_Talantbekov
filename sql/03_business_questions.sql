-- =====================================================================
-- 03_business_questions.sql
-- 7 business questions from the bank's management, answered with SQL.
-- Database: bank_berka, schema "bank" (built by 02_clean_model.sql).
-- Data period: 1993-01-01 to 1998-12-31.
-- =====================================================================


-- ---------------------------------------------------------------------
-- Q1. "How healthy is our loan portfolio? How many loans and how much
--      money are in each status?"
-- Techniques: GROUP BY, window function SUM() OVER () for shares.
-- ---------------------------------------------------------------------
SELECT
    status,
    status_desc,
    COUNT(*)                                                    AS loans,
    SUM(amount)                                                 AS total_amount,
    ROUND(100.0 * COUNT(*)    / SUM(COUNT(*))    OVER (), 1)    AS pct_of_loans,
    ROUND(100.0 * SUM(amount) / SUM(SUM(amount)) OVER (), 1)    AS pct_of_amount
FROM bank.loan
GROUP BY status, status_desc
ORDER BY status;


-- ---------------------------------------------------------------------
-- Q2. "Which regions have the highest share of bad loans? Is it the
--      regions with high unemployment?"
-- Bad loan = status B (finished, not paid) or D (running, in debt).
-- Techniques: JOIN of 3 tables, GROUP BY, RANK() window function.
-- ---------------------------------------------------------------------
SELECT
    d.region,
    COUNT(*)                                        AS loans,
    SUM(CASE WHEN l.is_bad THEN 1 ELSE 0 END)       AS bad_loans,
    ROUND(100.0 * AVG(CASE WHEN l.is_bad THEN 1 ELSE 0 END), 1) AS bad_loan_rate_pct,
    ROUND(AVG(d.unemployment_1996), 2)              AS avg_unemployment_1996_pct,
    ROUND(AVG(d.avg_salary))                        AS avg_salary,
    RANK() OVER (ORDER BY AVG(CASE WHEN l.is_bad THEN 1 ELSE 0 END) DESC) AS risk_rank
FROM bank.loan     l
JOIN bank.account  a ON a.account_id  = l.account_id
JOIN bank.district d ON d.district_id = a.district_id
GROUP BY d.region
ORDER BY risk_rank;


-- ---------------------------------------------------------------------
-- Q3. "Can we see a bad borrower BEFORE we give the loan? Do clients
--      who went into overdraft (negative balance) or paid penalty
--      interest before the loan default more often?"
-- Only transactions BEFORE the loan date are used, so the bank could
-- really know this at the moment of the decision.
-- Techniques: CTE, JOIN with a date condition, aggregation, CASE.
-- ---------------------------------------------------------------------
WITH history_before_loan AS (
    SELECT
        l.loan_id,
        l.is_bad,
        MIN(t.balance)                                            AS min_balance_before,
        COUNT(*) FILTER (WHERE t.purpose = 'penalty_interest')    AS penalty_count_before
    FROM bank.loan        l
    JOIN bank.transaction t
      ON t.account_id = l.account_id
     AND t.trans_date < l.loan_date
    GROUP BY l.loan_id, l.is_bad
),
flagged AS (
    SELECT
        loan_id,
        is_bad,
        CASE WHEN min_balance_before < 0 OR penalty_count_before > 0
             THEN 'warning sign before loan'
             ELSE 'clean history'
        END AS history_group
    FROM history_before_loan
)
SELECT
    history_group,
    COUNT(*)                                                    AS loans,
    SUM(CASE WHEN is_bad THEN 1 ELSE 0 END)                     AS bad_loans,
    ROUND(100.0 * AVG(CASE WHEN is_bad THEN 1 ELSE 0 END), 1)   AS bad_loan_rate_pct
FROM flagged
GROUP BY history_group
ORDER BY bad_loan_rate_pct DESC;


-- ---------------------------------------------------------------------
-- Q4. "Are big loans riskier than small loans?"
-- Techniques: CASE buckets, GROUP BY, ORDER BY a sort key.
-- ---------------------------------------------------------------------
SELECT
    CASE
        WHEN amount <  50000 THEN '1) under 50k'
        WHEN amount < 100000 THEN '2) 50k-100k'
        WHEN amount < 200000 THEN '3) 100k-200k'
        WHEN amount < 300000 THEN '4) 200k-300k'
        ELSE                      '5) 300k and more'
    END                                                         AS loan_size,
    COUNT(*)                                                    AS loans,
    ROUND(AVG(amount))                                          AS avg_amount,
    ROUND(AVG(monthly_payment))                                 AS avg_monthly_payment,
    SUM(CASE WHEN is_bad THEN 1 ELSE 0 END)                     AS bad_loans,
    ROUND(100.0 * AVG(CASE WHEN is_bad THEN 1 ELSE 0 END), 1)   AS bad_loan_rate_pct
FROM bank.loan
GROUP BY 1
ORDER BY 1;


-- ---------------------------------------------------------------------
-- Q5. "How fast is our customer base growing? How many new accounts
--      did we open each year, and how many do we have in total?"
-- Techniques: GROUP BY year, running total SUM() OVER (ORDER BY),
--             LAG() for change versus last year.
-- ---------------------------------------------------------------------
WITH yearly AS (
    SELECT
        EXTRACT(YEAR FROM open_date)::int AS open_year,
        COUNT(*)                          AS new_accounts
    FROM bank.account
    GROUP BY 1
)
SELECT
    open_year,
    new_accounts,
    SUM(new_accounts) OVER (ORDER BY open_year)                 AS total_accounts,
    new_accounts - LAG(new_accounts) OVER (ORDER BY open_year)  AS change_vs_last_year,
    ROUND(100.0 * (new_accounts - LAG(new_accounts) OVER (ORDER BY open_year))
                / LAG(new_accounts) OVER (ORDER BY open_year), 1) AS change_pct
FROM yearly
ORDER BY open_year;


-- ---------------------------------------------------------------------
-- Q6. "Which of our most valuable clients do not have a credit card
--      yet? Who should we offer a card to?"
-- Value = average account balance in 1998.
-- Techniques: several CTEs, NTILE() window function (5 groups),
--             LEFT JOIN, ROW_NUMBER() for a top-10 list.
-- ---------------------------------------------------------------------
WITH balance_1998 AS (
    SELECT account_id, AVG(balance) AS avg_balance
    FROM bank.transaction
    WHERE trans_date >= DATE '1998-01-01'
    GROUP BY account_id
),
card_accounts AS (
    SELECT DISTINCT d.account_id
    FROM bank.card        c
    JOIN bank.disposition d ON d.disp_id = c.disp_id
),
segmented AS (
    SELECT
        b.account_id,
        b.avg_balance,
        NTILE(5) OVER (ORDER BY b.avg_balance DESC) AS value_group,   -- 1 = top 20%
        (ca.account_id IS NOT NULL)                 AS has_card
    FROM balance_1998  b
    LEFT JOIN card_accounts ca ON ca.account_id = b.account_id
)
SELECT
    value_group,
    COUNT(*)                                                    AS accounts,
    ROUND(AVG(avg_balance))                                     AS avg_balance,
    ROUND(100.0 * AVG(CASE WHEN has_card THEN 1 ELSE 0 END), 1) AS card_penetration_pct,
    SUM(CASE WHEN has_card THEN 0 ELSE 1 END)                   AS accounts_without_card
FROM segmented
GROUP BY value_group
ORDER BY value_group;

-- Q6b. The 10 accounts with the highest balance that have no card:
--      a ready call list for the sales team (account owner shown).
WITH balance_1998 AS (
    SELECT account_id, AVG(balance) AS avg_balance
    FROM bank.transaction
    WHERE trans_date >= DATE '1998-01-01'
    GROUP BY account_id
),
card_accounts AS (
    SELECT DISTINCT d.account_id
    FROM bank.card c JOIN bank.disposition d ON d.disp_id = c.disp_id
),
ranked AS (
    SELECT
        b.account_id,
        ROUND(b.avg_balance) AS avg_balance_1998,
        ROW_NUMBER() OVER (ORDER BY b.avg_balance DESC) AS rn
    FROM balance_1998 b
    WHERE b.account_id NOT IN (SELECT account_id FROM card_accounts)
)
SELECT
    r.rn                AS rank_no,
    r.account_id,
    c.client_id         AS owner_client_id,
    c.gender,
    DATE_PART('year', AGE(DATE '1998-12-31', c.birth_date)) AS owner_age,
    di.district_name,
    r.avg_balance_1998
FROM ranked r
JOIN bank.disposition d  ON d.account_id = r.account_id AND d.disp_type = 'owner'
JOIN bank.client      c  ON c.client_id  = d.client_id
JOIN bank.district    di ON di.district_id = c.district_id
WHERE r.rn <= 10
ORDER BY r.rn;


-- ---------------------------------------------------------------------
-- Q7. "How do clients use their accounts? Is card payment growing,
--      or do people still use cash?"
-- Techniques: GROUP BY year, FILTER, LAG() for year-over-year growth.
-- ---------------------------------------------------------------------
WITH by_year AS (
    SELECT
        EXTRACT(YEAR FROM trans_date)::int                                 AS trans_year,
        COUNT(*)                                                           AS transactions,
        COUNT(*) FILTER (WHERE operation = 'cash_withdrawal')              AS cash_withdrawals,
        COUNT(*) FILTER (WHERE operation = 'card_withdrawal')              AS card_withdrawals,
        COUNT(*) FILTER (WHERE operation IN ('transfer_in', 'transfer_out')) AS transfers
    FROM bank.transaction
    GROUP BY 1
)
SELECT
    trans_year,
    transactions,
    ROUND(100.0 * cash_withdrawals / transactions, 1)          AS cash_share_pct,
    ROUND(100.0 * card_withdrawals / transactions, 2)          AS card_share_pct,
    ROUND(100.0 * transfers        / transactions, 1)          AS transfer_share_pct,
    card_withdrawals,
    ROUND(100.0 * (card_withdrawals - LAG(card_withdrawals) OVER (ORDER BY trans_year))
                / NULLIF(LAG(card_withdrawals) OVER (ORDER BY trans_year), 0), 0)
                                                               AS card_growth_vs_last_year_pct
FROM by_year
ORDER BY trans_year;
