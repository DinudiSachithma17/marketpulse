# MarketPulse – Global Stock Market & Company Intelligence Platform

## 1. Project Overview

MarketPulse is an end-to-end data engineering and business intelligence platform designed to collect, process, store and analyse global stock market and publicly listed company data.

The platform will combine historical stock market information with company financial statements to provide insights into market performance, company growth, profitability and industry trends.

## 2. Problem Statement

Financial market and company information is distributed across multiple data providers and regulatory databases. Analysing this information independently can make it difficult to compare companies, identify trends and understand historical performance.

MarketPulse aims to integrate relevant financial datasets into a centralised analytical platform.

## 3. Project Objectives

- Collect stock market and company financial data from reliable external sources.
- Develop automated Python-based data ingestion pipelines.
- Store original data and maintain historical records.
- Design and implement a PostgreSQL data warehouse.
- Apply data cleaning, transformation and validation.
- Analyse company performance and financial market trends.
- Develop interactive Power BI dashboards.
- Demonstrate professional data engineering practices through GitHub documentation.

## 4. Project Scope

### Stock Market Analytics
- Historical stock prices.
- Daily trading volume.
- Stock returns and volatility.
- Market index performance.
- Stock performance comparisons.

### Company Intelligence
- Company profiles.
- Market capitalisation rankings.
- Revenue and net profit rankings.
- Revenue and profit growth.
- Financial ratios.
- Industry and sector comparisons.

## 5. Initial Data Sources

- SEC EDGAR: official company filings and financial facts.
- Alpha Vantage: stock market historical data.
- Financial Modeling Prep: alternative company and market data source.

All sources will undergo an access, licensing, historical coverage and API quota assessment before implementation.

## 6. Technology Stack

- Python – data ingestion and processing.
- REST APIs – external data collection.
- PostgreSQL – database and data warehouse.
- SQL – data transformation and analysis.
- dbt – warehouse transformations and testing.
- Apache Airflow – pipeline orchestration.
- Power BI – business intelligence and visualisation.
- Git and GitHub – version control and documentation.
- Docker – reproducible environment.

## 7. High-Level Architecture

External Data Sources → Python Ingestion → Raw Data Storage → PostgreSQL Staging → Data Warehouse → dbt Transformations and Tests → Power BI.

Apache Airflow will be introduced for scheduling and orchestration.

## 8. Development Phases

1. Project planning and repository setup.
2. Data source research and feasibility testing.
3. Python API ingestion.
4. Raw data storage and PostgreSQL integration.
5. Data cleaning and transformation.
6. Data warehouse design and implementation.
7. SQL analytics and dbt development.
8. Pipeline automation and monitoring.
9. Power BI dashboard development.
10. Testing, documentation and final deployment.

## 9. Expected Outcomes

A functional, documented and reproducible financial data platform that demonstrates practical knowledge of data engineering, data warehousing, SQL analytics and business intelligence.

## 10. Initial Constraints and Assumptions

- Initial focus will be on global equities, beginning with a manageable selection of US-listed companies.
- Free data sources will be prioritised.
- API rate limits and provider licensing will determine the final data coverage.
- Historical and daily data will be prioritised over paid real-time feeds.
- The platform is intended for education, research and portfolio demonstration, not investment recommendations.

## 11. Project Success Criteria

The project will be considered successful when it can:

- Retrieve data from verified external sources.
- Load and preserve historical records.
- Update datasets incrementally.
- Store data in a properly modelled warehouse.
- Run data quality checks.
- Produce reproducible analytical results.
- Present useful company and market insights through Power BI.
- Explain the architecture, pipeline and design decisions through clear documentation.
