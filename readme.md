# MarketPulse — Financial Data Engineering Pipeline

![Status](https://img.shields.io/badge/Status-In%20Progress-orange)
![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?logo=postgresql&logoColor=white)
![dbt](https://img.shields.io/badge/dbt-FF694B?logo=dbt&logoColor=white)
![SQL](https://img.shields.io/badge/SQL-Database-blue)

## Project Overview

MarketPulse is an ongoing financial data engineering and analytics project designed to integrate stock market and corporate financial data into a centralized analytical platform.

The project follows an ELT (Extract, Load, Transform) architecture, focusing on reliable data ingestion, data quality validation, financial data standardization, dimensional modelling and business intelligence.

## Business Objective

The primary objective of MarketPulse is to investigate the relationship between corporate financial performance and stock market performance across different industries.

The project aims to answer the following business questions:

- How does corporate revenue growth relate to stock market returns?
- How does profitability relate to stock performance and volatility?
- How do financial and stock market performance relationships differ across industry sectors?
- What historical patterns can be identified by integrating corporate financial and market data?

## Project Scope

| Metric | Current Coverage |
|---|---:|
| US-listed companies | 50 |
| Industry sectors | 10 |
| External data sources | 2 |
| Weekly stock market records | 64,893 |
| Corporate financial observations | 1,429,440 |
| Total ingested records | 1,494,333 |
| Revenue mapping rules | 83 |

Record counts reflect the current dataset snapshot and may change with future data refreshes.

## Technology Stack

| Technology | Purpose | Status |
|---|---|---|
| Python | API integration, data extraction and ingestion | Implemented |
| PostgreSQL | Raw data storage and data processing | Implemented |
| SQL | Data profiling, validation and transformation | Profiling and validation implemented |
| REST APIs | External financial data acquisition | Implemented |
| dbt | SQL-based transformation and testing | Configured |
| Git and GitHub | Version control | In use |
| Power BI | Business intelligence and visualization | Planned |

## Data Sources

### Alpha Vantage

Provides historical weekly adjusted stock market data, including:

- Open, high, low and closing prices
- Adjusted closing prices
- Trading volume
- Dividend amounts

Source: https://www.alphavantage.co/

### SEC EDGAR

Provides corporate financial observations extracted from publicly available company filings through the SEC Company Facts API.

The dataset includes financial concepts, reporting periods, measurement units, filing dates, accession numbers and filing types.

Source: https://www.sec.gov/edgar/sec-api-documentation

## Project Architecture

```text
Alpha Vantage API       SEC EDGAR API
        |                     |
        +----------+----------+
                   |
          Python Extraction
                   |
          Raw File Storage
                   |
          PostgreSQL Loading
                   |
           Raw Data Schema
                   |
      Data Profiling & Validation
                   |
      Financial Metric Mapping
                   |
          dbt Transformations
                   |
       Dimensional Data Warehouse
                   |
          Analytical Models
                   |
         Power BI Dashboards
```

The extraction, loading, raw data validation and initial revenue mapping stages have been implemented. The dbt transformation environment has been configured, while transformation models and downstream analytical components remain under development.

## Implemented Features

### Data Extraction and Ingestion

- Python-based API integration with Alpha Vantage and SEC EDGAR.
- Historical weekly adjusted stock market data extraction.
- Extraction of structured US GAAP financial observations from SEC Company Facts.
- API rate-limit handling and ingestion error logging.
- Stock data refresh functionality, pending end-to-end refresh testing.

### PostgreSQL Data Storage

- Organized database schemas for raw data and transformation configuration.
- Transactional database loading with rollback on failure.
- Bulk data loading using PostgreSQL COPY.
- Record count reconciliation between extracted datasets and database tables.
- Ingestion metadata and download timestamp tracking.

### Data Profiling and Quality Validation

Implemented SQL-based validation to investigate:

- Missing values and duplicate observations.
- Company and historical data coverage.
- Stock price consistency and invalid values.
- Financial reporting periods and overlapping observations.
- Measurement unit inconsistencies.
- Repeated financial disclosures across filings.
- Ingestion metadata completeness.
- Historical revenue coverage gaps.

### Configuration-Driven Financial Mapping

Corporate financial reporting concepts vary across companies and historical periods.

To address these differences, MarketPulse implements a configuration-driven revenue mapping approach that includes:

- Company-specific financial concept mappings.
- Source tag prioritization.
- Measurement unit requirements.
- Historical mapping validity periods.
- Revenue coverage and continuity validation.

A total of 83 revenue mapping rules have been defined across 50 companies, addressing eight identified historical revenue coverage gaps at the candidate-data level.

Final standardized revenue selection and filing deduplication will be implemented in the transformation layer.

### dbt Environment Configuration

- Initialized a dedicated dbt project.
- Configured the PostgreSQL adapter.
- Configured environment-variable-based database credentials.
- Successfully validated the database connection.

## Database Organization

| Schema | Purpose | Status |
|---|---|---|
| `raw` | Original stock market and financial observations | Implemented |
| `config` | Financial metric mapping rules | Implemented |
| `staging` | Cleaned and standardized data models | Configured as dbt target |
| Data warehouse layer | Dimensional fact and dimension tables | Planned |
| Analytical layer | Business metrics and analytical datasets | Planned |

## Repository Structure

```text
MarketPulse/
|
|-- config/
|   |-- revenue_mapping.csv
|
|-- src/
|   |-- api_test.py
|   |-- ingest_sec.py
|   |-- extract_sec_facts.py
|   |-- load_to_postgres.py
|   |-- backfill_stock_metadata.py
|   |-- inspect_sec_data.py
|   |-- inspect_sec_observation.py
|   |-- load_revenue_mapping.py
|
|-- sql/
|   |-- migrations/
|   |-- profiling/
|   |-- validation/
|
|-- marketpulse_dbt/
|   |-- models/
|   |-- macros/
|   |-- tests/
|   |-- seeds/
|   |-- snapshots/
|   |-- dbt_project.yml
|
|-- .gitignore
|-- README.md
```

Raw datasets, credentials and local virtual environments are excluded from version control.

## Project Status

### Completed

- [x] Business objective and project architecture
- [x] Company and industry sector selection
- [x] External API integration
- [x] Python-based data extraction
- [x] PostgreSQL raw data loading
- [x] Ingestion metadata management
- [x] Raw data profiling
- [x] SQL-based data quality validation
- [x] Initial revenue mapping and coverage validation
- [x] dbt installation and database configuration

### Remaining Development

- [ ] dbt source registration and staging models
- [ ] Additional financial metric mappings
- [ ] Financial data standardization and filing deduplication
- [ ] Automated transformation tests
- [ ] Dimensional data warehouse implementation
- [ ] Financial and stock market analytical models
- [ ] Stock data refresh testing
- [ ] Power BI dashboard development
- [ ] Pipeline orchestration and automation
- [ ] End-to-end pipeline testing
- [ ] Final technical documentation

## Engineering Considerations

The project addresses several real-world financial data engineering challenges:

- Differences in financial reporting concepts across companies.
- Overlapping annual, quarterly and year-to-date reporting periods.
- Repeated financial disclosures and potential historical revisions.
- Incomplete trading-week observations.
- Historical adjusted stock price revisions.
- API rate limitations and ingestion reliability.
- Differences in historical data availability.

Raw observations are preserved separately from transformed datasets to maintain traceability and support reproducible transformations.

## Current Limitations

- The project currently covers a selected universe of 50 US-listed companies rather than the entire stock market.
- Historical data availability varies across companies.
- Revenue mapping requires final transformation-level validation.
- Incomplete trading-week observations require filtering before analytical use.
- The dimensional warehouse, analytical models, dashboards and automated orchestration are not yet implemented.

## Project Purpose

MarketPulse is developed as a personal data engineering portfolio project to demonstrate practical experience in API integration, data ingestion, relational databases, SQL, data quality management, financial data transformation and analytical pipeline development.

The project is intended for educational and analytical purposes, not investment recommendations.
