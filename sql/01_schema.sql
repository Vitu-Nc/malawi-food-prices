PRAGMA foreign_keys = ON;

CREATE TABLE dim_market (
    market_id INTEGER PRIMARY KEY,
    market TEXT NOT NULL,
    admin1 TEXT,
    admin2 TEXT,
    latitude REAL,
    longitude REAL,
    is_national_average INTEGER NOT NULL CHECK (is_national_average IN (0,1))
);

CREATE TABLE dim_commodity (
    commodity_id INTEGER PRIMARY KEY,
    commodity TEXT NOT NULL,
    category TEXT NOT NULL
);

CREATE TABLE dim_date (
    date_key INTEGER PRIMARY KEY,
    date TEXT NOT NULL,
    year INTEGER NOT NULL,
    month INTEGER NOT NULL
);

CREATE TABLE fact_prices (
    date_key INTEGER NOT NULL REFERENCES dim_date(date_key),
    market_id INTEGER NOT NULL REFERENCES dim_market(market_id),
    commodity_id INTEGER NOT NULL REFERENCES dim_commodity(commodity_id),
    unit TEXT NOT NULL,
    priceflag TEXT NOT NULL,
    price REAL NOT NULL CHECK (price > 0),
    usdprice REAL,
    PRIMARY KEY (date_key, market_id, commodity_id, unit)
);

CREATE TABLE fact_fx (
    date_key INTEGER NOT NULL REFERENCES dim_date(date_key),
    market_id INTEGER NOT NULL REFERENCES dim_market(market_id),
    mwk_per_usd REAL NOT NULL
);