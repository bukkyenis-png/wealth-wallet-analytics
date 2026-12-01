/*
USE CASE 7 — WITHDRAWAL ANOMALY SCREENING
Business question:
Which accounts show successful withdrawal patterns worth manual review?

Rules:
1. LARGE_SINGLE_WITHDRAWAL: a successful withdrawal >= ₦758,148.12
   (the validated 95th-percentile threshold in this dataset).
2. HIGH_FREQUENCY: at least 2 successful withdrawals in a rolling 7-day window.
3. MULTIPLE_DESTINATIONS: at least 2 distinct destination account numbers
   in a rolling 30-day window.

Important interpretation:
- Only successful, positive-value withdrawals are assessed.
- Duplicate account/reference combinations are deduplicated.
- For rules 2 and 3, one qualifying window is selected per account and rule
  (highest transaction count, then amount, then earliest window). This avoids
  summing overlapping windows as if they were separate sets of transactions.
- Rule 1 aggregates all large withdrawals per account.
- The account-level total sums amounts across triggered rules. A transaction
  can qualify under more than one rule, so this prioritisation total can
  double-count overlapping transactions. It is not a unique cash-out total.
- Flags are screening indicators for manual review, not proof of fraud.
*/

WITH cleaned AS (
    SELECT
        acct_no::bigint AS account_id,
        CASE
            WHEN TRIM(value_date::text) ~ '^\d{2}/\d{2}/\d{4}$'
            THEN TO_DATE(TRIM(value_date::text), 'DD/MM/YYYY')
            ELSE NULL
        END AS txn_date,
        amount::numeric AS amount,
        NULLIF(TRIM(reference_code), '') AS reference_code,
        NULLIF(TRIM(dest_account_no), '') AS dest_account_no,
        transaction_id::text AS transaction_id
    FROM wallet_transactions
    WHERE UPPER(TRIM(txn_type)) = 'WITHDRAWAL'
      AND UPPER(TRIM(status)) = 'SUCCESSFUL'
      AND amount::numeric > 0
),
deduped AS (
    SELECT account_id, txn_date, amount, reference_code,
           dest_account_no, transaction_id
    FROM (
        SELECT c.*,
               ROW_NUMBER() OVER (
                   PARTITION BY account_id,
                                COALESCE(reference_code, transaction_id)
                   ORDER BY txn_date, transaction_id
               ) AS rn
        FROM cleaned c
        WHERE txn_date IS NOT NULL
    ) x
    WHERE rn = 1
),
large_withdrawals AS (
    SELECT
        account_id,
        'LARGE_SINGLE_WITHDRAWAL'::text AS rule_triggered,
        COUNT(*)::int AS flagged_txn_count,
        SUM(amount) AS total_flagged_amount,
        MAX(amount) AS max_single_withdrawal,
        NULL::int AS distinct_destinations,
        MIN(txn_date) AS window_start,
        MAX(txn_date) AS window_end
    FROM deduped
    WHERE amount >= 758148.12
    GROUP BY account_id
),
seven_day_windows AS (
    SELECT
        a.account_id,
        a.txn_date AS window_start,
        COUNT(*)::int AS flagged_txn_count,
        SUM(b.amount) AS total_flagged_amount,
        MAX(b.amount) AS max_single_withdrawal
    FROM deduped a
    JOIN deduped b
      ON b.account_id = a.account_id
     AND b.txn_date BETWEEN a.txn_date AND a.txn_date + 6
    GROUP BY a.account_id, a.txn_date
    HAVING COUNT(*) >= 2
),
seven_day_ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (
               PARTITION BY account_id
               ORDER BY flagged_txn_count DESC,
                        total_flagged_amount DESC,
                        window_start
           ) AS window_rank
    FROM seven_day_windows
),
high_frequency AS (
    SELECT
        account_id,
        'HIGH_FREQUENCY'::text AS rule_triggered,
        flagged_txn_count,
        total_flagged_amount,
        max_single_withdrawal,
        NULL::int AS distinct_destinations,
        window_start,
        window_start + 6 AS window_end
    FROM seven_day_ranked
    WHERE window_rank = 1
),
thirty_day_windows AS (
    SELECT
        a.account_id,
        a.txn_date AS window_start,
        COUNT(*)::int AS flagged_txn_count,
        SUM(b.amount) AS total_flagged_amount,
        MAX(b.amount) AS max_single_withdrawal,
        COUNT(DISTINCT b.dest_account_no)::int AS distinct_destinations
    FROM deduped a
    JOIN deduped b
      ON b.account_id = a.account_id
     AND b.txn_date BETWEEN a.txn_date AND a.txn_date + 29
    WHERE b.dest_account_no IS NOT NULL
    GROUP BY a.account_id, a.txn_date
    HAVING COUNT(DISTINCT b.dest_account_no) >= 2
),
thirty_day_ranked AS (
    SELECT *,
           ROW_NUMBER() OVER (
               PARTITION BY account_id
               ORDER BY distinct_destinations DESC,
                        flagged_txn_count DESC,
                        total_flagged_amount DESC,
                        window_start
           ) AS window_rank
    FROM thirty_day_windows
),
multiple_destinations AS (
    SELECT
        account_id,
        'MULTIPLE_DESTINATIONS'::text AS rule_triggered,
        flagged_txn_count,
        total_flagged_amount,
        max_single_withdrawal,
        distinct_destinations,
        window_start,
        window_start + 29 AS window_end
    FROM thirty_day_ranked
    WHERE window_rank = 1
),
flagged AS (
    SELECT * FROM large_withdrawals
    UNION ALL
    SELECT * FROM high_frequency
    UNION ALL
    SELECT * FROM multiple_destinations
)
SELECT
    f.account_id,
    am.user_ref_no,
    UPPER(TRIM(am."KYC_Status")) AS kyc_status,
    am.created_on AS account_created_on,
    f.rule_triggered,
    f.flagged_txn_count,
    f.total_flagged_amount,
    f.max_single_withdrawal,
    f.distinct_destinations,
    f.window_start,
    f.window_end,
    SUM(f.total_flagged_amount) OVER (
        PARTITION BY f.account_id
    ) AS total_flagged_amount_per_account
FROM flagged f
LEFT JOIN accounts_master am
  ON am.account_id::bigint = f.account_id
ORDER BY total_flagged_amount_per_account DESC,
         f.total_flagged_amount DESC,
         f.account_id,
         f.rule_triggered;
