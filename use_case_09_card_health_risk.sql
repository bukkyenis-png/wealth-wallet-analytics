/*
USE CASE 9 — CARD HEALTH AND FAILED AUTO-INVEST RISK
Analysis date frozen at 30 November 2026 for reproducibility.

Classification precedence:
1. CARD_NOT_FOUND
2. INACTIVE_CARD
3. ALREADY_EXPIRED (expiry month ended before the analysis date)
4. EXPIRES_BEFORE_NEXT_RUN (not already expired, but expires before the next run)
5. EXPIRING_WITHIN_60_DAYS
6. HEALTHY

A card is valid through the last calendar day of its MM/YY expiry month.
Only enabled auto-invest rules are assessed. Unix epoch values are converted
to Africa/Lagos local dates.
*/

-- 1. Rule-level assessment: returns at-risk rules only.
WITH
params AS (
    SELECT DATE '2026-11-30' AS analysis_date
),
cards AS (
    SELECT
        card_id::int AS card_id,
        user_id::bigint AS card_owner_id,
        CASE
            WHEN UPPER(TRIM(is_active::text)) IN ('1', 'TRUE', 'T') THEN 1
            ELSE 0
        END AS is_active,
        (TO_DATE('01/' || TRIM(expiry_dt), 'DD/MM/YY')
            + INTERVAL '1 month')::date - 1 AS expiry_end
    FROM payment_methods
),
enabled_rules AS (
    SELECT
        rule_id,
        account_id::bigint AS account_id,
        saved_card_ref::int AS card_id,
        UPPER(TRIM(frequency)) AS frequency,
        recurring_amount::numeric AS recurring_amount,
        (TO_TIMESTAMP(next_run_epoch::bigint)
            AT TIME ZONE 'Africa/Lagos')::date AS next_run_date
    FROM auto_invest_rules
    WHERE UPPER(TRIM(is_enabled::text)) = 'TRUE'
),
assessed AS (
    SELECT
        r.*,
        c.card_owner_id,
        c.is_active,
        c.expiry_end,
        p.analysis_date,
        CASE
            WHEN c.card_id IS NULL THEN 'CARD_NOT_FOUND'
            WHEN c.card_owner_id <> r.account_id THEN 'CARD_OWNER_MISMATCH'
            WHEN c.is_active = 0 THEN 'INACTIVE_CARD'
            WHEN c.expiry_end < p.analysis_date THEN 'ALREADY_EXPIRED'
            WHEN r.next_run_date >= p.analysis_date
                 AND c.expiry_end < r.next_run_date
                THEN 'EXPIRES_BEFORE_NEXT_RUN'
            WHEN c.expiry_end <= p.analysis_date + 60
                THEN 'EXPIRING_WITHIN_60_DAYS'
            ELSE 'HEALTHY'
        END AS risk_reason
    FROM enabled_rules r
    CROSS JOIN params p
    LEFT JOIN cards c ON c.card_id = r.card_id
)
SELECT
    account_id,
    rule_id,
    card_id,
    CASE
        WHEN card_id IS NULL THEN 'Not found'
        WHEN is_active = 1 THEN 'Active'
        ELSE 'Inactive'
    END AS card_status,
    TO_CHAR(expiry_end, 'YYYY-MM') AS expiry_month,
    next_run_date,
    frequency,
    recurring_amount,
    risk_reason
FROM assessed
WHERE risk_reason <> 'HEALTHY'
ORDER BY next_run_date, account_id, rule_id;


-- 2. Summary by risk reason, including overdue scheduled runs.
WITH
params AS (
    SELECT DATE '2026-11-30' AS analysis_date
),
cards AS (
    SELECT
        card_id::int AS card_id,
        user_id::bigint AS card_owner_id,
        CASE
            WHEN UPPER(TRIM(is_active::text)) IN ('1', 'TRUE', 'T') THEN 1
            ELSE 0
        END AS is_active,
        (TO_DATE('01/' || TRIM(expiry_dt), 'DD/MM/YY')
            + INTERVAL '1 month')::date - 1 AS expiry_end
    FROM payment_methods
),
enabled_rules AS (
    SELECT
        rule_id,
        account_id::bigint AS account_id,
        saved_card_ref::int AS card_id,
        recurring_amount::numeric AS recurring_amount,
        (TO_TIMESTAMP(next_run_epoch::bigint)
            AT TIME ZONE 'Africa/Lagos')::date AS next_run_date
    FROM auto_invest_rules
    WHERE UPPER(TRIM(is_enabled::text)) = 'TRUE'
),
assessed AS (
    SELECT
        r.*,
        CASE
            WHEN c.card_id IS NULL THEN 'CARD_NOT_FOUND'
            WHEN c.card_owner_id <> r.account_id THEN 'CARD_OWNER_MISMATCH'
            WHEN c.is_active = 0 THEN 'INACTIVE_CARD'
            WHEN c.expiry_end < p.analysis_date THEN 'ALREADY_EXPIRED'
            WHEN r.next_run_date >= p.analysis_date
                 AND c.expiry_end < r.next_run_date
                THEN 'EXPIRES_BEFORE_NEXT_RUN'
            WHEN c.expiry_end <= p.analysis_date + 60
                THEN 'EXPIRING_WITHIN_60_DAYS'
            ELSE 'HEALTHY'
        END AS risk_reason
    FROM enabled_rules r
    CROSS JOIN params p
    LEFT JOIN cards c ON c.card_id = r.card_id
)
SELECT
    risk_reason,
    COUNT(*) AS active_rules,
    COUNT(DISTINCT account_id) AS affected_accounts,
    ROUND(SUM(recurring_amount), 2) AS amount_per_run_ngn,
    COUNT(*) FILTER (WHERE next_run_date < DATE '2026-11-30') AS overdue_rules,
    ROUND(
        SUM(recurring_amount) FILTER (
            WHERE next_run_date < DATE '2026-11-30'
        ), 2
    ) AS overdue_amount_per_run_ngn
FROM assessed
GROUP BY risk_reason
ORDER BY active_rules DESC;


-- 3. Weekly-equivalent volume by risk reason and frequency.
-- Uses the same convention as Use Case 4:
-- DAILY x 7; WEEKLY x 1; MONTHLY x 12 / 52.
WITH
params AS (
    SELECT DATE '2026-11-30' AS analysis_date
),
cards AS (
    SELECT
        card_id::int AS card_id,
        user_id::bigint AS card_owner_id,
        CASE
            WHEN UPPER(TRIM(is_active::text)) IN ('1', 'TRUE', 'T') THEN 1
            ELSE 0
        END AS is_active,
        (TO_DATE('01/' || TRIM(expiry_dt), 'DD/MM/YY')
            + INTERVAL '1 month')::date - 1 AS expiry_end
    FROM payment_methods
),
enabled_rules AS (
    SELECT
        rule_id,
        account_id::bigint AS account_id,
        saved_card_ref::int AS card_id,
        UPPER(TRIM(frequency)) AS frequency,
        recurring_amount::numeric AS recurring_amount,
        (TO_TIMESTAMP(next_run_epoch::bigint)
            AT TIME ZONE 'Africa/Lagos')::date AS next_run_date
    FROM auto_invest_rules
    WHERE UPPER(TRIM(is_enabled::text)) = 'TRUE'
),
assessed AS (
    SELECT
        r.*,
        CASE
            WHEN c.card_id IS NULL THEN 'CARD_NOT_FOUND'
            WHEN c.card_owner_id <> r.account_id THEN 'CARD_OWNER_MISMATCH'
            WHEN c.is_active = 0 THEN 'INACTIVE_CARD'
            WHEN c.expiry_end < p.analysis_date THEN 'ALREADY_EXPIRED'
            WHEN r.next_run_date >= p.analysis_date
                 AND c.expiry_end < r.next_run_date
                THEN 'EXPIRES_BEFORE_NEXT_RUN'
            WHEN c.expiry_end <= p.analysis_date + 60
                THEN 'EXPIRING_WITHIN_60_DAYS'
            ELSE 'HEALTHY'
        END AS risk_reason
    FROM enabled_rules r
    CROSS JOIN params p
    LEFT JOIN cards c ON c.card_id = r.card_id
)
SELECT
    risk_reason,
    frequency,
    COUNT(*) AS active_rules,
    ROUND(SUM(recurring_amount), 2) AS amount_per_run_ngn,
    ROUND(SUM(
        CASE frequency
            WHEN 'DAILY' THEN recurring_amount * 7
            WHEN 'WEEKLY' THEN recurring_amount
            WHEN 'MONTHLY' THEN recurring_amount * 12.0 / 52
            ELSE 0
        END
    ), 2) AS weekly_equivalent_ngn
FROM assessed
GROUP BY risk_reason, frequency
ORDER BY risk_reason, frequency;


-- 4. Data-quality check: verify every enabled rule maps to its card and owner.
SELECT
    COUNT(*) AS enabled_rules,
    COUNT(*) FILTER (WHERE pm.card_id IS NULL) AS missing_card_matches,
    COUNT(*) FILTER (
        WHERE pm.card_id IS NOT NULL
          AND pm.user_id::bigint <> air.account_id::bigint
    ) AS card_owner_mismatches
FROM auto_invest_rules air
LEFT JOIN payment_methods pm
  ON pm.card_id::int = air.saved_card_ref::int
WHERE UPPER(TRIM(air.is_enabled::text)) = 'TRUE';
