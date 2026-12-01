--Use case 4

--Business question: 
/*What share of customers with a saved card have an active auto invest rule, 
and what recurring naira volume is scheduled per week if every active rule runs on time.

--Delivarables: 
An adoption rate figure plus a projected weekly recurring volume, normalizing frequency and the is_enabled flag first.*/


WITH
clean_cards AS (                       
    SELECT card_id::int AS card_id,
           user_id::bigint AS account_id
    FROM   payment_methods
),
clean_rules AS (                       
    SELECT rule_id,
           account_id::bigint AS account_id,
           UPPER(TRIM(frequency)) AS frequency,
           COALESCE(recurring_amount::numeric, 0) AS recurring_amount,
           (UPPER(TRIM(is_enabled::text)) = 'TRUE') AS is_enabled
    FROM   auto_invest_rules
),
customers_with_saved_cards AS (                       
    SELECT DISTINCT c.account_id
    FROM   clean_cards c
    JOIN   accounts_master a ON a.account_id::bigint = c.account_id
),
active_rules AS (                      
    SELECT r.*,
           CASE r.frequency
                WHEN 'DAILY'   THEN r.recurring_amount * 7
                WHEN 'WEEKLY'  THEN r.recurring_amount
                WHEN 'MONTHLY' THEN r.recurring_amount * 12.0 / 52   -- 12 runs a year / 52 weeks
                ELSE 0
           END AS weekly_amount
    FROM   clean_rules r
    WHERE  r.is_enabled
),
auto_invest_adopters AS (                          -- card holders that have >= 1 active rule
    SELECT DISTINCT h.account_id
    FROM   customers_with_saved_cards h
    JOIN   active_rules r ON r.account_id = h.account_id
)
SELECT (SELECT COUNT(*) FROM customers_with_saved_cards ) AS customers_with_saved_card,
       (SELECT COUNT(*) FROM auto_invest_adopters) AS customers_with_active_rule,
       ROUND(100.0 * (SELECT COUNT(*) FROM auto_invest_adopters)
                   / NULLIF((SELECT COUNT(*) FROM customers_with_saved_cards ), 0), 2) AS adoption_rate_pct,
       (SELECT COUNT(*) FROM active_rules) AS active_rules,
       ROUND((SELECT SUM(weekly_amount) FROM active_rules), 2) AS projected_weekly_volume_ngn;


--weekly volume broken down by frequency 
WITH
clean_rules AS (
    SELECT rule_id,
           UPPER(TRIM(frequency))                   AS frequency,
           COALESCE(recurring_amount::numeric, 0)   AS recurring_amount,
           (UPPER(TRIM(is_enabled::text)) = 'TRUE') AS is_enabled
    FROM   auto_invest_rules
)
SELECT frequency,
       COUNT(*)  AS active_rules,
       SUM(recurring_amount) AS amount_per_run_ngn,
       ROUND(SUM(CASE frequency WHEN 'DAILY'   THEN recurring_amount * 7
                                WHEN 'WEEKLY'  THEN recurring_amount
                                WHEN 'MONTHLY' THEN recurring_amount * 12.0 / 52
                                ELSE 0 END), 2) AS weekly_volume_ngn
FROM   clean_rules
WHERE  is_enabled
GROUP  BY frequency
ORDER  BY weekly_volume_ngn DESC;


-- data-quality evidence (values found before cleaning) 
SELECT 'frequency'  AS field, frequency::text  AS raw_value, COUNT(*) AS n FROM auto_invest_rules GROUP BY 2
UNION ALL
SELECT 'is_enabled' AS field, is_enabled::text AS raw_value, COUNT(*) AS n FROM auto_invest_rules GROUP BY 2
ORDER  BY field, n DESC;
