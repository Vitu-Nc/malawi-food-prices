-- Malawi food prices: analysis queries (SQLite)
-- Conventions: maize priced per KG, National Average excluded (is_national_average = 0),
-- SOS (Marka) and exchange-rate rows already removed during cleaning.

-- Q1. Row counts by year and category (sanity check across the star schema).
SELECT d.year, c.category, COUNT(*) AS rows
FROM fact_prices f
JOIN dim_date d ON d.date_key = f.date_key
JOIN dim_commodity c ON c.commodity_id = f.commodity_id
GROUP BY d.year, c.category
ORDER BY d.year, rows DESC;

-- Q2. Monthly average maize price and month-on-month change.
-- Method: market-level rows only; months_gap shows when LAG compares across a missing month,
-- so mom_pct is only valid where months_gap = 1.
WITH monthly AS (
    SELECT d.date_key, d.year, d.month, AVG(f.price) AS p, COUNT(DISTINCT f.market_id) AS markets
    FROM fact_prices f
    JOIN dim_date d ON d.date_key = f.date_key
    JOIN dim_commodity c ON c.commodity_id = f.commodity_id
    JOIN dim_market m ON m.market_id = f.market_id
    WHERE c.commodity = 'Maize' AND f.unit = 'KG' AND m.is_national_average = 0
    GROUP BY d.date_key, d.year, d.month
)
SELECT year, month, markets, ROUND(p, 1) AS avg_price,
       ROUND(100.0 * (p - LAG(p) OVER (ORDER BY date_key)) / LAG(p) OVER (ORDER BY date_key), 1) AS mom_pct,
       (year * 12 + month) - LAG(year * 12 + month) OVER (ORDER BY date_key) AS months_gap
FROM monthly
ORDER BY date_key DESC;

-- Q3. Maize price by region, Sept-Dec 2025.
-- Method: markets with at least 3 observations; averaged by market first, then by region.
WITH mkt AS (
    SELECT m.admin1, m.market, AVG(f.price) AS mkt_avg, COUNT(*) AS obs
    FROM fact_prices f
    JOIN dim_market m ON m.market_id = f.market_id
    JOIN dim_commodity c ON c.commodity_id = f.commodity_id
    JOIN dim_date d ON d.date_key = f.date_key
    WHERE c.commodity = 'Maize' AND f.unit = 'KG' AND m.is_national_average = 0
      AND d.year = 2025 AND d.month IN (9, 10, 11, 12)
    GROUP BY m.admin1, m.market
    HAVING COUNT(*) >= 3
)
SELECT admin1, COUNT(*) AS markets, ROUND(AVG(mkt_avg), 1) AS avg_of_markets,
       ROUND(MIN(mkt_avg), 1) AS cheapest, ROUND(MAX(mkt_avg), 1) AS dearest
FROM mkt
GROUP BY admin1
ORDER BY avg_of_markets DESC;

-- Q4. Most expensive maize markets, Sept-Dec 2025.
-- Method: only markets that reported in all four months, so each is compared over the same window.
SELECT m.market, m.admin1, COUNT(*) AS obs, ROUND(AVG(f.price), 1) AS avg_price,
       RANK() OVER (ORDER BY AVG(f.price) DESC) AS price_rank
FROM fact_prices f
JOIN dim_market m ON m.market_id = f.market_id
JOIN dim_commodity c ON c.commodity_id = f.commodity_id
JOIN dim_date d ON d.date_key = f.date_key
WHERE c.commodity = 'Maize' AND f.unit = 'KG' AND m.is_national_average = 0
  AND d.year = 2025 AND d.month IN (9, 10, 11, 12)
GROUP BY m.market, m.admin1
HAVING COUNT(DISTINCT f.date_key) = 4
ORDER BY price_rank
LIMIT 10;

-- Q5. Fixed-basket maize trend, 2003-2021.
-- Method: 34 markets with 150+ reported maize months (Southern 15, Central 13, Northern 6);
-- months with fewer than 20 of those markets reporting are excluded (40 of 228 months).
-- Prices are MWK and USD per KG (USD uses the exchange rate in the source data).
WITH qualifying AS (
    SELECT f.market_id
    FROM fact_prices f
    JOIN dim_commodity c ON c.commodity_id = f.commodity_id
    JOIN dim_market mk ON mk.market_id = f.market_id
    WHERE c.commodity = 'Maize' AND f.unit = 'KG' AND mk.is_national_average = 0
      AND f.date_key BETWEEN 20030101 AND 20211201
    GROUP BY f.market_id
    HAVING COUNT(DISTINCT f.date_key) >= 150
)
SELECT d.year, d.month, f.date_key,
       COUNT(DISTINCT f.market_id) AS markets,
       ROUND(AVG(f.price), 1) AS avg_mwk,
       ROUND(AVG(f.usdprice), 3) AS avg_usd
FROM fact_prices f
JOIN dim_date d ON d.date_key = f.date_key
JOIN dim_commodity c ON c.commodity_id = f.commodity_id
WHERE c.commodity = 'Maize' AND f.unit = 'KG'
  AND f.market_id IN (SELECT market_id FROM qualifying)
  AND f.date_key BETWEEN 20030101 AND 20211201
GROUP BY d.year, d.month, f.date_key
HAVING COUNT(DISTINCT f.market_id) >= 20
ORDER BY f.date_key;