-- use case 6

--Business question:
/*Which funding channel, card or bank transfer, converts best, and where is the failure rate concentrated.

--Delivarables:
A breakdown of deposit volume, success rate, and failure rate by payment_source, trended by month.*/

-- monthly trend by payment_source 
WITH clean_transactions AS (
    SELECT
        transaction_id::text AS transaction_id,
        UPPER(TRIM(txn_type)) AS txn_type,
        UPPER(TRIM(payment_source)) AS payment_source,
        amount::numeric AS amount,
        -- only parse DD/MM/YYYY, else NULL
        CASE
            WHEN TRIM(value_date::text) ~ '^\d{2}/\d{2}/\d{4}$'
            THEN TO_DATE(TRIM(value_date::text), 'DD/MM/YYYY')
            ELSE NULL
        END AS value_date,
        NULLIF(TRIM(reference_code), '') AS reference_code,
        UPPER(TRIM(status)) AS status
    FROM wallet_transactions
),

ranked AS (
    SELECT
        t.*,
        ROW_NUMBER() OVER (
            PARTITION BY COALESCE(reference_code, transaction_id)
            ORDER BY
            CASE status
                    WHEN 'SUCCESSFUL' THEN 1
                    WHEN 'PENDING' THEN 2
                    ELSE 3
            END,
            transaction_id
        ) AS rn
    FROM clean_transactions t
),

deposits AS (
    SELECT *
    FROM ranked
    WHERE rn = 1
      AND txn_type = 'DEPOSIT'
      AND payment_source IN ('CARD', 'BANK_TRANSFER')
      AND value_date IS NOT NULL
)

-- MONTHLY TREND BY PAYMENT_SOURCE
SELECT
    DATE_TRUNC('month', value_date)::date AS month,
    payment_source,
    COUNT(*) AS attempts,
    COUNT(*) FILTER (WHERE status = 'SUCCESSFUL') AS successful,
    COUNT(*) FILTER (WHERE status = 'FAILED') AS failed,
    COUNT(*) FILTER (WHERE status = 'PENDING') AS pending,
    COUNT(*) FILTER (WHERE status NOT IN ('SUCCESSFUL', 'FAILED', 'PENDING')) AS other_status,
    SUM(amount) AS attempted_volume_ngn,
    SUM(amount) FILTER (WHERE status = 'SUCCESSFUL') AS successful_volume_ngn,
    ROUND(100.0 * COUNT(*) FILTER (WHERE status = 'SUCCESSFUL') / COUNT(*), 2) AS success_rate_pct,
    ROUND(100.0 * COUNT(*) FILTER (WHERE status = 'FAILED') / COUNT(*), 2) AS failure_rate_pct
FROM deposits
GROUP BY 1, 2
ORDER BY 1, 2;


-- WHICH FUNDING CHANNEL CONVERTS BEST + WHERE FAILURES CONCENTRATE
WITH clean_transactions AS (
    SELECT
        transaction_id::text AS transaction_id,
        UPPER(TRIM(txn_type)) AS txn_type,
        UPPER(TRIM(payment_source)) AS payment_source,
        amount::numeric AS amount,
        NULLIF(TRIM(reference_code), '') AS reference_code,
        UPPER(TRIM(status)) AS status
    FROM wallet_transactions
),
ranked AS (
    SELECT
        t.*,
        ROW_NUMBER() OVER (
            PARTITION BY COALESCE(reference_code, transaction_id)
            ORDER BY
                CASE status
                    WHEN 'SUCCESSFUL' THEN 1
                    WHEN 'PENDING' THEN 2
                    ELSE 3
                END,
                transaction_id
        ) AS rn
    FROM clean_transactions t
),
deposits AS (
    SELECT *
    FROM ranked
    WHERE rn = 1
      AND txn_type = 'DEPOSIT'
      AND payment_source IN ('CARD', 'BANK_TRANSFER')
),
by_channel AS (
    SELECT
        payment_source,
        COUNT(*) AS attempts,
        COUNT(*) FILTER (WHERE status = 'SUCCESSFUL') AS successful,
        COUNT(*) FILTER (WHERE status = 'FAILED') AS failed,
        SUM(amount) FILTER (WHERE status = 'SUCCESSFUL') AS successful_volume_ngn,
        SUM(amount) FILTER (WHERE status = 'FAILED') AS failed_volume_ngn
    FROM deposits
    GROUP BY payment_source
)
SELECT
    payment_source,
    attempts,
    successful,
    failed,
    successful_volume_ngn,
    failed_volume_ngn,
    ROUND(100.0 * successful / NULLIF(attempts, 0), 2) AS success_rate_pct,
    ROUND(100.0 * failed / NULLIF(attempts, 0), 2) AS failure_rate_pct,
    ROUND(100.0 * failed / NULLIF(SUM(failed) OVER (), 0), 2) AS share_of_all_failures_pct
FROM by_channel
ORDER BY success_rate_pct DESC;


-- DATA-QUALITY EVIDENCE
SELECT
    COUNT(*) AS total_rows,
    COUNT(NULLIF(TRIM(reference_code), '')) AS rows_with_reference,
    COUNT(DISTINCT NULLIF(TRIM(reference_code), '')) AS distinct_reference_codes,
    COUNT(NULLIF(TRIM(reference_code), '')) - COUNT(DISTINCT NULLIF(TRIM(reference_code), '')) AS duplicate_reference_rows,
    COUNT(*) - COUNT(NULLIF(TRIM(reference_code), '')) AS rows_with_null_or_empty_reference
FROM wallet_transactions;