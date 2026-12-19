# Czech Bank Analytics with SQL (Berka dataset)

**Course:** Business Analytics — Final Project
**Student:** Talantbekov Nazarbek
**Tool:** PostgreSQL 16/17 + pgAdmin 4

I act as a business analyst for a retail bank. I use the bank's database to answer 7 management questions about loan risk, customer growth, cross-selling and payment habits.

## 1. The data

Real, anonymized data from a Czech bank, published for the PKDD'99 Discovery Challenge (Berka & Sochorova).
Source files: <https://github.com/ldaniel/fgv-exploratory-data-analysis/tree/master/data>
Data description: <https://sorry.vse.cz/~berka/challenge/pkdd1999/berka.htm>

The data covers 1993–1998 and has 8 related tables:

| Table (schema `bank`) | Rows | What it holds | Links to |
|---|---|---|---|
| `district` | 77 | Region data: salary, unemployment, crime | — |
| `account` | 4,500 | Bank accounts, open date, branch district | district |
| `client` | 5,369 | Clients: gender, birth date, home district | district |
| `disposition` | 5,369 | Who can use which account (owner / user) | client, account |
| `card` | 892 | Credit cards: junior / classic / gold | disposition |
| `loan` | 682 | Loans: amount, duration, payment, status A–D | account |
| `permanent_order` | 6,471 | Standing payment orders | account |
| `transaction` | 1,056,319 | All account transactions | account |

```
district ──< account ──< transaction
   │            │ ──< loan
   │            │ ──< permanent_order
   └──< client ─┴──< disposition ──< card
```

Loan status: **A** finished, paid · **B** finished, not paid · **C** running, OK · **D** running, client in debt.
In this project a **bad loan** = status B or D.

## 2. Project files

| File | What it does |
|---|---|
| `data/*.asc` | The 8 original data files (`trans.asc` is split into 3 parts of ~23 MB) |
| `sql/00_load_raw.sql` | Creates schema `raw` and loads the 8 files as they are (all text) |
| `sql/01_data_quality_checks.sql` | Checks for missing values, duplicates, broken links, wrong codes |
| `sql/02_clean_model.sql` | Cleans the data and builds schema `bank` with primary and foreign keys |
| `sql/03_business_questions.sql` | 7 business questions and their SQL answers |
| `sql/04_kpis.sql` | 5 KPIs, each with a definition |
| `sql/05_summary_report.sql` | Summary report: KPI table + region scorecard |
| `results/*.txt` | The output of every query, for checking |
| `Manager_Memo.docx` | 1–2 page memo: findings, recommendations, limits |

## 3. How to run

1. Open **pgAdmin 4** and connect to your PostgreSQL server (version 16 or newer).
2. Right-click **Databases → Create → Database…**, name it `bank_berka`, click **Save**.
3. Right-click `bank_berka` → **PSQL Tool**. In the window that opens, run:

```
\cd 'C:/path/to/this/project/folder'
\i sql/00_load_raw.sql
\i sql/01_data_quality_checks.sql
\i sql/02_clean_model.sql
```

   `00_load_raw.sql` loads the 8 files from `data/` with `\copy` (about 1 minute).
   `02_clean_model.sql` builds the clean schema `bank` and prints the row counts.
4. Right-click `bank_berka` → **Query Tool**. Open `sql/03_business_questions.sql`, `sql/04_kpis.sql` or `sql/05_summary_report.sql` (folder icon) and press **F5**.
   To run one query only, select it with the mouse and press **F5**.

The same commands also work in **SQL Shell (psql)** from the Start menu.

## 4. Data quality checks (`01_data_quality_checks.sql`)

| Check | Result | What I did in `02_clean_model.sql` |
|---|---|---|
| Duplicate IDs in all 8 tables | 0 duplicates | Added primary keys |
| More than one loan per account | 0 | Added `UNIQUE (account_id)` on loans |
| Fully duplicated transaction rows | 1 pair (same account, day, 0.00 interest, same balance) | Kept the first row, removed 1 |
| Broken links (orphan rows) | 0 in all 5 links checked | Added foreign keys |
| Missing `operation` in transactions | 183,114 rows (17.3%) — all are interest credits | Labelled them `interest_credit` |
| Missing `k_symbol` (purpose) | 535,314 rows (50.7%), as NULL, empty text or a space | Turned all of them into NULL |
| Missing partner bank / account | 782,812 / 760,931 rows | Turned empty text into NULL; normal for cash operations |
| `"?"` used for a missing value | District 69 (Jesenik): unemployment 1995 and crimes 1995 | Turned `"?"` into NULL |
| Wrong transaction type code | 16,666 rows have `VYBER` instead of `VYDAJ` | Both mean money out → `debit` |
| Dates stored as text `YYMMDD` | All date columns | Converted to `DATE` |
| Gender hidden in birth number | Women have month + 50 | Split into `birth_date` and `gender` |
| Czech codes | e.g. `PRIJEM`, `VKLAD`, `SIPO` | Translated to English labels |

## 5. Business questions (`03_business_questions.sql`)

| # | Question | SQL used |
|---|---|---|
| Q1 | How healthy is our loan portfolio? | GROUP BY, `SUM() OVER ()` |
| Q2 | Which regions have the most bad loans, and is it linked to unemployment? | 3-table JOIN, `RANK()` |
| Q3 | Can we see a bad borrower before giving the loan? | CTEs, JOIN with a date condition |
| Q4 | Are big loans riskier than small loans? | CASE buckets |
| Q5 | How fast is the customer base growing? | running `SUM() OVER`, `LAG()` |
| Q6 | Which valuable clients do not have a credit card yet? | CTEs, `NTILE()`, `ROW_NUMBER()`, LEFT JOIN |
| Q7 | Is card payment growing, or do clients still use cash? | `FILTER`, `LAG()` |

## 6. KPIs (`04_kpis.sql`)

| KPI | Value | Meaning |
|---|---|---|
| Bad Loan Rate | 11.1 % | Share of loans in status B or D |
| Money at Risk | 15.1 % | Share of the loan amount in bad loans |
| Card Penetration | 19.8 % | Share of accounts with a credit card |
| Single-Product Clients | 68.8 % | Share of accounts with no card and no loan |
| Avg Balance per Account (1998) | 38,964 CZK | How much money clients keep with the bank |

## 7. Limits

- The data is from 1993–1998 and from one bank; results show patterns, not today's market.
- No accounts were opened in 1998, so growth in 1998 cannot be measured.
- There are only 76 bad loans, so rates by region rest on 1–18 bad loans each.
- The data has no income per client and no reason for default.
