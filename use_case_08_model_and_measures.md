# Use Case 8 — Executive AUM and Growth Dashboard

The interactive Power BI report was built and exported to the consolidated PDF. The `.pbix`
file is not included because the project brief explicitly says Power BI files do not need to
be submitted due to file-size constraints.

## Data model
- `portfolio_holdings`: investment trades and principal.
- `investment_products`: product master and asset class.
- `accounts_master`: account and KYC attributes.
- `wallet_transactions`: deposits and withdrawals.
- `DateTable`: calendar fields used by the visuals.

## Transformations
- Convert `value_date` from `DD/MM/YYYY` text to Date.
- Standardise text fields with trim and consistent casing.
- Convert numeric fields to numeric data types.
- Remove duplicate wallet transaction reference rows for deposit analysis.
- Establish one-to-many, single-direction relationships from dimensions to facts.

## Key measures
```DAX
Signed Principal =
IF (
    portfolio_holdings[trade_type] = "BUY",
    portfolio_holdings[total_principal],
    IF (
        portfolio_holdings[trade_type] = "SELL",
        -portfolio_holdings[total_principal],
        0
    )
)

Net Invested =
SUM ( portfolio_holdings[Signed Principal] )

AUM (Cumulative Net Principal) =
VAR SelectedDate = MAX ( DateTable[Date] )
RETURN
    CALCULATE (
        [Net Invested],
        FILTER ( ALL ( DateTable ), DateTable[Date] <= SelectedDate )
    )

Active Investors =
DISTINCTCOUNT ( portfolio_holdings[account_fk] )

Successful Deposits =
CALCULATE (
    SUM ( wallet_transactions[amount] ),
    wallet_transactions[txn_type] = "DEPOSIT",
    wallet_transactions[status] = "SUCCESSFUL"
)

Successful Withdrawals =
CALCULATE (
    SUM ( wallet_transactions[amount] ),
    wallet_transactions[txn_type] = "WITHDRAWAL",
    wallet_transactions[status] = "SUCCESSFUL"
)

Net Deposits =
[Successful Deposits] - [Successful Withdrawals]
```

Deposit success rate is successful deposit transactions divided by all deposit attempts.

## Visuals and filters
- KPI cards: cumulative net principal, active investors, net deposits, deposit success rate.
- Line chart: cumulative net principal by asset class.
- Column chart: successful deposits versus successful withdrawals.
- Slicers: KYC status, year and month.

## Interpretation and limitations
The product table contains current prices but no historical price series. Therefore, the dashboard's
“AUM” is cumulative net BUY principal less SELL principal (a cost-basis proxy), not a true
market-valued AUM measure. The report should label this definition clearly.

If a chart groups all years by calendar month number, it shows a month-of-year comparison rather
than a continuous month-by-month time series. Use a Year-Month field for a true chronological trend.

The figures shown in the project report include ₦1.73bn cumulative net principal, 506 active
investors, ₦953.70m net deposits and an 87.41% deposit success rate. These are dataset-period
results, not necessarily current live platform KPIs.
