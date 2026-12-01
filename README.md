# Wealth & Wallet Analytics Capstone

A portfolio project analysing a synthetic Nigerian digital wealth-management platform using
PostgreSQL, DBeaver and Power BI.

## Project overview
The project explores customer wallets, deposits and withdrawals, investment holdings, saved
payment cards and recurring auto-invest rules. The analyses focus on product adoption, payment
channel performance, withdrawal risk, executive reporting and card-related auto-invest risk.

## Tools
- PostgreSQL
- DBeaver
- Power BI
- SQL (CTEs, joins, aggregations, window functions, date and text transformations)

## Use cases included
| Use case | Analysis | Main output |
|---|---|---|
| 4 | Auto-invest adoption | Adoption rate and weekly-equivalent recurring volume |
| 6 | Funding channel performance | Deposit success/failure rates by card and bank transfer |
| 7 | Withdrawal anomaly screening | Accounts flagged for manual review under three screening rules |
| 8 | Executive AUM and growth dashboard | Interactive Power BI dashboard and exported report |
| 9 | Card health and failed auto-invest risk | Enabled rules affected by inactive or expiring cards |

## Repository structure
```text
wealth-wallet-analytics/
├── README.md
├── SQL/
│   ├── use_case_04_auto_invest_adoption.sql
│   ├── use_case_06_funding_channel_performance.sql
│   ├── use_case_07_withdrawal_anomaly_screening.sql
│   └── use_case_09_card_health_risk.sql
├── PowerBI/
│   └── use_case_08_model_and_measures.md
└── report/
    ├── wealth_analytics_capstone.pdf
    └── use_case_09_correction_addendum.pdf
```

## Selected findings
- **Use Case 4:** 161 of 400 customers with saved cards had at least one enabled auto-invest rule
  (40.25% adoption). The projected weekly-equivalent recurring volume was ₦8,004,393.27.
- **Use Case 6:** Bank transfer had an 88.86% deposit success rate and card had an 86.47% rate
  after deduplicating repeated reference codes.
- **Use Case 7:** 82 unique accounts generated 96 rule flags. Flags indicate patterns for manual
  review, not confirmed fraud.
- **Use Case 8:** The report showed ₦1.73bn cumulative net principal, 506 active investors,
  ₦953.70m net deposits and an 87.41% deposit success rate. The reported AUM is a cost-basis
  proxy (cumulative net principal), not market-valued AUM.
- **Use Case 9 (corrected at 30 November 2026):** 56 enabled rules across 44 accounts were
  classified as card-related risk. Their combined weekly-equivalent amount was ₦1,720,371.74.
  A separate schedule check found 89 enabled rules with overdue next-run dates; 25 overlap with
  the card-risk group, while 64 have healthy card status and need separate schedule investigation.

## Method notes
- Raw source tables were preserved; cleaning and standardisation were performed in SQL queries
  using CTEs and in Power Query.
- The weekly-equivalent convention is daily amount × 7, weekly amount × 1, and monthly amount
  × 12 / 52.
- Use Case 7 flags are screening indicators only. Its account-level prioritisation total can count
  the same withdrawal under more than one rule.
- Use Case 9 uses a fixed analysis date of 30 November 2026 so that expiry classifications are
  reproducible.

## Data privacy
This repository intentionally excludes raw datasets, transaction-level exports, customer names,
account-level result files, card numbers/tokens, credentials and learner identifiers. Do not commit
source data or database connection details. The SQL scripts are provided to demonstrate the
analysis logic; running them against the original dataset will return account-level operational
records and should be done only in an appropriately controlled environment.

## Reproducibility
1. Load the six source tables into PostgreSQL using the schema and column names from the project.
2. Open the relevant `.sql` file in DBeaver.
3. Confirm that the source tables and data types match the assumptions documented in each script.
4. Run the queries and compare outputs with the findings in the report.
5. Review the Power BI model notes for the dashboard definitions and limitations.

The dataset is synthetic and the analysis is for educational/portfolio purposes, not production
fraud adjudication or financial advice.
