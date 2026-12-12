# MarketPulse – Data Source Research

## 1. Purpose

This document identifies and evaluates potential external data sources for the MarketPulse project.

## 2. Required Data

### Stock Market Data
- Stock ticker symbol
- Trading date
- Opening price
- Highest price
- Lowest price
- Closing price
- Adjusted closing price (if available)
- Trading volume

### Company Financial Data
- Company name
- Company identifier (CIK)
- Stock ticker
- Industry and sector (where available)
- Revenue
- Net income
- Total assets
- Total liabilities
- Reporting period

## 3. Potential Data Providers

### SEC EDGAR
- Purpose: Company filings and financial information.
- Data format: JSON.
- API key: Not required for public data APIs.
- Coverage: Companies reporting to the US SEC.
- Documentation: https://www.sec.gov/search-filings/edgar-application-programming-interfaces

### Alpha Vantage
- Purpose: Historical stock market data.
- Data format: JSON or CSV.
- API key: Required.
- Coverage: Supported international stock symbols.
- Documentation: https://www.alphavantage.co/documentation/

### Financial Modeling Prep
- Purpose: Company profiles, financial statements and market data.
- Data format: JSON.
- API key: Required.
- Free plan: 250 API calls per day.
- Documentation: https://site.financialmodelingprep.com/pricing-plans

## 4. Evaluation Criteria

Each provider will be evaluated based on:

1. Data availability.
2. Historical data coverage.
3. Free API limits.
4. Data accuracy and reliability.
5. Company and market coverage.
6. Data licensing and usage restrictions.
7. Ease of integration with Python.

## 5. Current Status

Initial research completed. Provider selection and practical API testing are pending.

## 6. Important Note

The initial implementation will focus on a manageable selection of US-listed companies. International coverage will be expanded only when reliable and appropriately licensed data sources are identified.
