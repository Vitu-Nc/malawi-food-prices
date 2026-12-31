# Malawi# Malawi Food Prices: SQL, Python and Power BI

An end-to-end analysis of WFP retail food prices in Malawi: cleaning in Python, a star schema in SQLite, analysis in SQL, a Power BI dashboard, and a backtested forecasting baseline.

**Data:** World Food Programme (WFP) Malawi food prices from the Humanitarian Data Exchange (`wfp_food_prices_mwi.csv`, downloaded 4 December 2026). Contributor: WFP - World Food Programme. License: [Creative Commons Attribution for Intergovernmental Organisations (CC BY-IGO)](https://docs.humdata.org/about/data-licenses). Dataset page: https://data.humdata.org/dataset/wfp-food-prices-for-malawi

**Tools:** Python (pandas, statsmodels), SQLite, SQL (CTEs, window functions), Power BI, Git and GitHub.

## Data cleaning
1. Loaded 90,164 rows x 16 columns.
2. Removed 717 rows with currency SOS. All come from a market called "Marka" and look like non-Malawi data (my interpretation; not stated in the source).
3. Moved 46 exchange-rate rows (unit `USD/LCU`) into their own table, because they are not prices.
4. Flagged the 645 "National Average" rows (no location) with `is_national_average` so they can be excluded from market comparisons.
5. Dropped `pricetype`, which is "Retail" on every row.
6. Kept `priceflag` (aggregate / actual) as a column.
7. Result: 89,401 price rows. Checks confirmed zero duplicates on date, market, commodity and unit.

## Data model (SQLite)
- `fact_prices`: one row per date, market, commodity and unit (89,401 rows)
- `fact_fx`: unofficial exchange rates in MWK per USD (46 monthly rows, January 2023 to October 2026, all from one market)
- `dim_market` (130), `dim_commodity` (59), `dim_date` (434 months)

Schema: `sql/01_schema.sql`, with primary keys, foreign keys and a `price > 0` check.

## Analysis
Queries are in `sql/02_analysis.sql`: joins across the star, CTEs, `LAG` for month-on-month change, `RANK` for market rankings, and a fixed-basket trend.

### Maize prices by region, Sept-Dec 2025
Markets with at least 3 observations, averaged by market and then by region (MWK per KG):

| Region | Markets | Average | Cheapest | Dearest |
|---|---|---|---|---|
| Southern | 53 | 1,315 | 1,128 | 1,463 |
| Central | 27 | 1,180 | 1,049 | 1,352 |
| Northern | 14 | 1,052 | 794 | 1,233 |

Southern markets tend to be pricier, but the ranges overlap heavily. The data does not show why.

### Maize price trend, 2004-2021
![Maize price, fixed basket](images/maize_basket.png)

- Fixed basket of 34 markets with 150+ reported maize months (Southern 15, Central 13, Northern 6).
- Months with fewer than 20 of those markets reporting are excluded (40 of 228), leaving 188.
- 2003 has no month with 20 or more basket markets reporting, so it is excluded and the series starts in 2004.
- In MWK, the yearly average rose from about 16 per KG (2004) to about 195 (2019). This is consistent with kwacha depreciation, though the data does not separate it from domestic inflation.
- In USD, yearly average prices stayed between about 0.11 and 0.36 per KG with no clear long-run trend, using the dataset's own exchange rates. Single months reach about 0.5.
- The dataset's exchange rate is stepwise: the implied rate (`price / usdprice`) is about 141 MWK per USD for 2004-2008, then changes in jumps. This looks like an official or managed rate (to be verified against a published series), not a market rate, so the USD figures are the dataset's own conversion and not independent market-rate evidence.
- For 2023-2026 the gap is visible inside the data: the 46 `USD/LCU` rows (from one market) show an unofficial rate rising from 1,300 to over 4,000 MWK per USD, while the implied rate behind the dataset's USD prices stays near 1,733 from late 2023. USD prices for those years are therefore about 15% to about 65% lower than the unofficial rate would give, with the gap widening over time. This covers 2023 onward only, so it does not test the 2004-2021 basket.
- Sensitivity check: lowering the threshold to 10 or 15 markets changed yearly USD averages by less than 0.02 in every year except 2020 (0.310 vs 0.341).

## Dashboard
Built in Power BI on the star schema, with two pages.

**Page 1: Price explorer.** Slicers for commodity, region and year, cards for average price, markets reporting and observations, a regional bar chart and a market table. The page is filtered to unit = KG and excludes National Average rows. Prices are comparable only within one commodity and unit, and an average over all years mixes very different price levels, so select a single year.

![Price explorer, all years](images/dashboard_page1.png)
*Default view: maize, all years. The average card mixes 1990-2026 prices, so it is not meaningful on its own.*

![Price explorer, maize 2025](images/dashboard_page1_maize_2025.png)
*Filtered view: maize, 2025.*

**Page 2: Maize trend (fixed basket).** The 34-market basket in USD and MWK per KG, plus a yearly table showing how many valid months each year has, so partial years are visible. Lines join across excluded months.

![Maize trend](images/dashboard_page2.png)

The `.pbix` file is not in the repo. The tables are exported to CSV from the notebook and loaded into Power BI (see below).

## Forecasting baseline
Notebook: `notebooks/02_forecast_maize.ipynb`. The aim is a backtested baseline for the monthly maize price in USD per KG (fixed 34-market basket, 2004-2021), not a prediction of the real market.

**Method.** 216 monthly slots, 188 valid, 28 missing. Gaps of one or two months were linearly interpolated (8 months). Longer gaps stay missing. Every model was scored only on months that really exist. Two tests were used: a holdout (train to Dec 2019, test 2020-21, 13 valid months, up to 24 months ahead) and a rolling origin (expanding window, ten 12-month test years from 2009 to 2018).

**Seasonality.** From full years only, prices are about 24% below the yearly average in May and about 17% above it in December. The cycle is consistent at harvest and varies much more in the lean season.

| Model | Rolling MAE | vs naive | Years better than naive (of 10) | Holdout MAE |
|---|---|---|---|---|
| Naive (last value) | 0.082 | 1.00 | n/a | 0.148 |
| Seasonal naive | 0.095 | 1.16 | 4 | 0.107 |
| Level x season | 0.075 | 0.92 | 5 | 0.102 |
| Holt-Winters | 0.073 | 0.89 | 5 | 0.111 |
| SARIMAX (fixed order, untuned) | 0.100 | 1.23 | 4 | 0.197 |

MAE is in USD per KG. Rolling-origin MAPE is 32-45% for the models and 37% for naive. It is high because prices swing 2-3x within a year and MAPE inflates when the actual price is low, so MAE is used for the comparison and MAPE is reported in the notebook only.

**Result.** No model beats naive reliably. Holt-Winters and level x season average slightly lower error, but the gain is about one standard error (the ten test years overlap, so this is a rough guide), they win 5 of 10 years, and without 2009 they match naive (0.070 and 0.075 vs 0.073). The reason is that year-to-year level shifts are larger than the seasonal swing: the median yearly change in the basket's average price is about 0.34 in log terms (roughly 40%), against about 0.11 (roughly 12%) for the typical seasonal deviation, measured on 8 consecutive full-year pairs. Combining the latest level with the seasonal shape therefore helps only marginally.

![Holdout forecast](images/forecast_holdout.png)

**Uncertainty.** The 80% interval from rolling-origin errors spans 0.62x to 1.61x of the forecast. On the 2020-21 holdout it covered 7 of 13 months (54%, against 80% intended), because prices fell far below the level the forecast started from. The intervals are too narrow for a regime change.

**Why there is no forward forecast.** The basket has no valid months after 2021 and there is no maize data from September 2022 to February 2025, so a forecast beyond 2021 could not be checked.

**Extension tested and rejected: exogenous variables.** Before building an exogenous model, I checked the candidate predictors in `notebooks/03_forecast_exogenous.ipynb`. Fuel prices (diesel, kerosene, petrol) are missing for 102 of 216 months in 2004-2021, with a longest gap of 19 months, so filling them would mean inventing about half the series. The dataset's exchange rate is stepwise (see above) and is derived from the same prices as the USD target, so it is not a usable independent driver. Rainfall is not in the dataset and was not tested. No exogenous forecast was built.

## Recommendations
Who this is for: programme teams, food-security planners and donors who budget or buy around maize prices. The impacts below are expected benefits, not measured ones. Each recommendation shows how confident the evidence lets me be.

**1. Judge price pressure in real or USD terms, not kwacha alone.**
- *Insight:* The basket's yearly average rose from about 16 to about 195 MWK per KG (2004-2019), while the dataset's USD averages stayed between about 0.11 and 0.36.
- *Action:* Show a USD or CPI-adjusted series next to MWK, and index transfer values and budgets to a price series instead of a fixed MWK amount. Build the USD series from an independent, published exchange rate.
- *Impact:* Transfers keep their purchasing power, and a nominal rise is not mistaken for a supply shock.
- *Confidence:* Low to medium. The dataset's exchange rate is stepwise and probably an official rate, which may differ from the rate people actually paid, and nothing here is inflation-adjusted. From 2023 the gap to the unofficial rates in the data is large. The principle (look beyond nominal kwacha) is sound, but the size of the effect is not established by this data.

**2. Plan buying and support around the harvest cycle.**
- *Insight:* Prices run about 24% below the yearly average in May and about 17% above it in December, so May is roughly 35% cheaper than December. The harvest-season pattern is consistent across years; the lean season varies more.
- *Action:* Schedule stock purchases for April to June and budget lean-season support for December to March.
- *Impact:* Lower cost per tonne bought at harvest, and earlier readiness for the lean season.
- *Confidence:* High for the pattern (11 full years). Storage and financing costs are not included.

**3. Budget with ranges, not point forecasts.**
- *Insight:* Year-to-year level shifts (about 0.34 in log terms) are roughly three times the seasonal swing (about 0.11). No model reliably beat "next month equals this month", and the 80% interval covered only 7 of 13 holdout months.
- *Action:* Start from the latest observed price, apply the seasonal shape, and hold a contingency sized to the wide interval (0.62x to 1.61x). Alert on sharp month-on-month moves.
- *Impact:* Avoids false precision and sizes contingency funds to the real uncertainty.
- *Confidence:* Medium. The sample is short (10 test years, 13 holdout months).

**4. Fix the maize data gap.**
- *Insight:* There is no maize market data from September 2022 to February 2025, and market coverage changed over time.
- *Action:* Collect maize prices consistently in a fixed core set of markets (the 34-market basket is a starting point) and publish the number of reporting markets with every price figure.
- *Impact:* Makes monitoring and forecasting possible in the period that most needs it.
- *Confidence:* High that the gap exists. The data does not show why.

**How to measure the impact later:** compare actual purchase prices with the May and December seasonal indices (2), log monthly forecast errors against the latest-price baseline (3), and report valid market-months per quarter (4).

## Limitations
- MWK prices are not inflation-adjusted. USD uses the exchange rate in the source, so it is not inflation-adjusted either.
- The dataset's exchange rate is stepwise (about 141 MWK per USD for 2004-2008, then jumps), probably an official rate. Its USD prices should not be read as market-rate evidence.
- From 2023, the dataset's USD prices use a nearly fixed rate (about 1,733 MWK per USD) while the single-market unofficial rates in `fact_fx` reached 3,500-5,000. USD figures after 2022 should not be read as market-rate prices.
- There is no maize market data from September 2022 to February 2025.
- Market coverage grew from 27 markets (2003) to over 100, and commodity coverage widened sharply in 2020-21 and 2025-26. Averages across all markets or commodities are not comparable across years.
- Years with fewer than 12 valid months (2009, 2010, 2011, 2014, 2015, 2020, 2021) are partial. Maize prices are seasonal, so compare only full years.
- Data before 2003 is almost entirely fuel prices at national level.
- Fuel prices are missing for 47% of months in 2004-2021, so they could not be used as a predictor.
- 2026 is partial (data to 15 November).
- Units differ (KG, heap, bunch and others). Prices are compared only within one commodity and unit.
- HDX updates this dataset monthly. A newer version (modified 6 December 2026) exists, so figures here may differ slightly from the current file.
- The forecasting models use only past prices. They ignore weather, harvest size, policy and exchange rates, and were tested on a short sample (10 test years, 13 holdout months). SARIMAX used one fixed order and was not tuned.

## How to reproduce
1. Download the CSV from HDX into `data/`.
2. Create a virtual environment: `uv venv venv`, then `uv pip install pandas numpy ipykernel matplotlib statsmodels scikit-learn`.
3. Run `notebooks/01_load_and_clean.ipynb` to build the database.
4. Run the queries in `sql/02_analysis.sql`.
5. Export the tables to CSV (`data/powerbi/`) and load them into Power BI. Relate `date_key`, `market_id` and `commodity_id` from `fact_prices` to the three dimension tables (one-to-many, single direction). Keep `maize_basket` unrelated.
6. Run `notebooks/02_forecast_maize.ipynb`. It reads `data/powerbi/maize_basket.csv` from the export step.
7. Optional: run `notebooks/03_forecast_exogenous.ipynb` to reproduce the fuel and exchange-rate coverage checks, including the 2023+ comparison of `fact_fx` with the implied rate.

`data/` and the `.db` file are not in the repo.

## What's next
- Rebuild the USD series from an independent, published exchange rate, and add a CPI series for inflation-adjusted prices. This would test depreciation against domestic inflation, and show how far the official rate diverged from the rate people actually paid.
- A SARIMAX order chosen by AIC on training data only
- Seasonal adjustment before yearly averaging
- PostgreSQL version of the database