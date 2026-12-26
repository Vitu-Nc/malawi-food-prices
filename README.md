# Malawi Food Prices: SQL, Python and Power BI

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
- `fact_fx`: unofficial exchange rates (46 rows)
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
- In MWK, the yearly average rose from about 16 per KG (2004) to about 195 (2019). This mostly reflects kwacha depreciation.
- In USD, yearly average prices stayed between about 0.11 and 0.36 per KG with no clear long-run trend, using the dataset's own exchange rates. Single months reach about 0.5.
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

## Limitations
- MWK prices are not inflation-adjusted. USD uses the exchange rate in the source, so it is not inflation-adjusted either.
- There is no maize market data from September 2022 to February 2025.
- Market coverage grew from 27 markets (2003) to over 100, and commodity coverage widened sharply in 2020-21 and 2025-26. Averages across all markets or commodities are not comparable across years.
- Years with fewer than 12 valid months (2009, 2010, 2011, 2014, 2015, 2020, 2021) are partial. Maize prices are seasonal, so compare only full years.
- Data before 2003 is almost entirely fuel prices at national level.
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

`data/` and the `.db` file are not in the repo.

## What's next
- Forecast revisited with exogenous variables (rainfall, fuel price, exchange rate) and a SARIMAX order chosen by AIC on training data only
- Seasonal adjustment before yearly averaging
- Inflation-adjusted prices using a CPI series
- PostgreSQL version of the database