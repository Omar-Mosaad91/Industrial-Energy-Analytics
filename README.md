<div align="center">

# ⚡ Industrial Energy

### An end-to-end Energy Analytics solution for a manufacturing facility

**Raw meter files → Python (PyArrow + pandas) → SQL Server star schema → a six-page Power BI report.**

![Python](https://img.shields.io/badge/Python-3776AB?style=for-the-badge&logo=python&logoColor=white)
![PyArrow](https://img.shields.io/badge/PyArrow-D00000?style=for-the-badge&logo=apache&logoColor=white)
![pandas](https://img.shields.io/badge/pandas-150458?style=for-the-badge&logo=pandas&logoColor=white)
![SQL Server](https://img.shields.io/badge/SQL%20Server-CC2927?style=for-the-badge&logo=microsoftsqlserver&logoColor=white)
![Power BI](https://img.shields.io/badge/Power%20BI-F2C811?style=for-the-badge&logo=powerbi&logoColor=black)
![DAX](https://img.shields.io/badge/DAX-0078D4?style=for-the-badge)


![Industrial Energy landing page](images/00_landing.png)

</div>

---

## 📌 Table of Contents

1. [Project Overview](#-project-overview)
2. [My Contribution](#-my-contribution-omar-mosaad)
3. [The Data](#-the-data)
4. [Architecture](#-architecture)
5. [Step 1: Python and PyArrow](#-step-1-python-and-pyarrow)
6. [Step 2: SQL Server](#-step-2-sql-server)
7. [Step 3: The Data Model](#-step-3-the-data-model)
8. [Step 4: The Power BI Report](#-step-4-the-power-bi-report)
9. [Key Findings](#-key-findings)
10. [Recommendations](#-recommendations)
11. [Tech Stack](#-tech-stack)
12. [Dataset and Attribution](#-dataset-and-attribution)
13. [What This Repository Contains](#-what-this-repository-contains)
14. [License and Contact](#-license-and-contact)

---

## 🎯 Project Overview

A factory consumes electricity every second of every day. The hard question is not *how much* energy is used, but **where it goes, when it is used, and how much of it is wasted**.

**Industrial Energy** answers that question. It takes raw, asset-level meter readings and turns them into a clean data model and an interactive six-page Power BI report that lets an operations team:

- see the **big picture**: total consumption and which asset families drive it,
- drill down to **each asset** and compare machines,
- understand **when** energy is used: hours of the day, night vs day, weekdays vs weekends,
- find **idle waste** and estimate the **cost and CO₂ savings** of reducing it,
- check **how much the data can be trusted** before acting on it,
- and **forecast** the next 30 days while flagging unusual demand.

> **In one sentence:** reliable data turns into smarter energy decisions.

---

## 👤 My Contribution (Omar Mosaad)

- **Data collection:** gathered the project's energy dataset.
- **Data combination:** used **PyArrow** to combine the partitioned Parquet files into a single columnar table.
- **Data cleaning:** cleaned and prepared the data for analysis.
- **Dashboard:** built the Power BI dashboard.

---

## 🗂 The Data

The project is built on an **open industrial energy dataset** measured at a medium-scale manufacturing facility, with asset-level meters on presses, compressors, air handling units, heat pumps, mixers and utilities, plus supply and distribution-level meters (grid connection, PV generation, sub-distribution boards).

| Item | Value |
|---|---|
| Monitored assets | **43** |
| 15-minute windows (ALL-phase) | **1,039,873** (≈ **1.04M** readings) |
| Period | 31 Dec 2024 to 31 Dec 2025 (UTC) |
| Format | Parquet files in a Hive-style layout (one partition per asset per day); CSV mirror available |
| Already provided by the source | Energy, demand, data coverage and reliability indicators for every window |
| Asset metadata | An `AssetList` file: asset type, manufacturer, model, communication protocol, acquisition pathway, stream dates, sub-meter flag |

**Get the data:** [Dataset on Zenodo](https://doi.org/10.5281/zenodo.19180972) · [Dataset paper (MDPI Data)](https://www.mdpi.com/2306-5729/11/5/101). Full credit in [Dataset and Attribution](#-dataset-and-attribution).

> The raw data is **not** included in this repository. Download it from the links above.

---

## 🏗 Architecture

![Data pipeline](images/architecture.png)

| Step | Tool | What happens |
|---|---|---|
| **1. Raw data** | Parquet files | 43 assets, 15-minute windows through 2025, stored as thousands of small files partitioned by asset and date |
| **2. Python** | **PyArrow** and pandas | PyArrow gathers all the partitioned files into **one table**; pandas checks, filters, cleans, validates and exports it |
| **3. SQL Server** | T-SQL | Staging tables, bulk load, typed tables, generated date and time dimensions |
| **4. Star schema** | SQL Server | `fact_energy` with `dim_asset`, `dim_date`, `dim_time` and enforced keys |
| **5. Power BI** | Power Query, DAX | Model, measures, scenario parameters and the six report pages |

---

## 🐍 Step 1: Python and PyArrow

The dataset is published as **Parquet files in a Hive-style partitioned layout**: one small file per asset per day (`asset_id=…/dt_utc=…`). That is **thousands of separate files**, which cannot be analyzed as they are.

**This is where PyArrow comes in.**

- **PyArrow's dataset reader** is pointed at the data folder with Hive partitioning. It scans every partition file and **combines them into a single table**, with no manual opening and stitching of files.
- The result is converted to a **pandas** DataFrame: **4,103,703 rows × 19 columns** (every phase of every asset).

Why PyArrow? It reads partitioned data natively, works column by column, and handles a dataset of this size quickly and with less memory than looping over files.

After that, the notebook follows a clear sequence:

| Stage | What was done |
|---|---|
| **1. Understand** | Shape, data types, summary statistics, `head` / `tail`, unique values: **43 assets**, **4 phases** (L1, L2, L3, ALL), 96 time slots per day, 366 dates |
| **2. Quality check** | Null counts (the only column with nulls is `AvgPower_kW_15m`) and a duplicate check (**0 duplicate rows**) |
| **3. Filter to the ALL phase** | The release stores each asset per phase *and* as a combined **ALL** phase. Keeping only ALL gives **one row per asset per 15-minute window: 1,039,873 rows** |
| **4. Clean** | Timestamps parsed, duplicates dropped on *(asset, window start)*, redundant columns removed (`Phase` and the two partition columns) |
| **5. Fix data types** | The local date becomes a real date, and the local timestamp (Europe/Dublin) has its timezone info removed so it loads cleanly into SQL Server |
| **6. Build the asset table** | The dataset's `AssetList` metadata is loaded, its key is renamed to `AssetId`, and stream start / end become real datetimes. It describes **15 asset types** and flags **41 sub-meters** vs 2 main meters |
| **7. Validate** | Every asset in the fact table exists in the asset list (**0 missing**); `Demand_kW` equals 4 × `Energy_kWh_15m` on **every row**; a per-asset summary (rows, first / last window, reliability share, total kWh, peak kW) |
| **8. Export** | Two flat files, **`fact_energy`** and **`dim_asset`**, feed the SQL Server stage |

The per-asset summary already surfaced the weak spots that appear later in the **Data Trust** page: for example `p_f` shows only about **70.6%** reliable windows.

Note: the quality indicators (`DataCoveragePct`, `ReliableCoveragePct`, `IsReliableWindow`) and the local-time columns come **from the source dataset**; the project keeps them and builds the Data Trust page on them.

---

## 🗄 Step 2: SQL Server

The prepared data is loaded into a dedicated database, **`EnergyDW`**, in a clear sequence:

1. **Staging tables:** the exported files are bulk-loaded as-is into staging tables, so a bad value can never block the load.
2. **Typed tables:** data is then moved into properly typed tables with **safe conversions** (`TRY_CAST` / `TRY_CONVERT`). Values that cannot be converted become `NULL` instead of breaking the process.
3. **Generated dimensions:** `dim_date` is generated for the full analysis period (with year, quarter, month, weekday and an `IsWeekend` flag), and `dim_time` is generated as the **96 fifteen-minute slots of a day**, each labeled **Day** (06:00 to 21:59) or **Night**.
4. **Constraints:** primary keys and **foreign keys** link the fact table to every dimension, which protects the integrity of the model.

---

## 🧩 Step 3: The Data Model

![Star schema (ERD)](images/Model.png)

**What the diagram shows:** a classic **star schema** with one fact table and three dimensions. Each fact row links to exactly one asset, one date and one time slot.

| Table | Role | Key columns |
|---|---|---|
| **`fact_energy`** | One row per asset per 15-minute window | `Energy_kWh_15m`, `Demand_kW`, `AvgPower_kW_15m`, `DataCoveragePct`, `IsReliableWindow`, `ReliableCoveragePct`, local time columns |
| **`dim_asset`** | Describes each meter / machine | `asset_type`, manufacturer, model, communication protocol, `is_submeter` |
| **`dim_date`** | Calendar | year, quarter, month, day name, **`IsWeekend`** |
| **`dim_time`** | Time of day | hour, minute, **`Shift`** (Day / Night) |

- Most `fact_energy` columns (energy, demand, coverage and reliability) come straight from the source dataset; the model organizes them for analysis.
- The **composite primary key** of the fact table is *asset + window start*, so a reading can never be duplicated.
- `dim_date` and `dim_time` are what make *weekday vs weekend* and *day vs night* analysis possible in one click.
- On top of this model, Power BI adds **DAX measures** (total energy, load factor, night share, reliable data %, idle energy, idle cost, saving, demand vs rated), a **machine state** classification (Off / Idle / Active) that powers the Waste Radar, and **scenario parameters** (tariff, CO₂ factor and reduction %) so savings can be recalculated on demand.

---

## 📊 Step 4: The Power BI Report

The report has **six pages**, designed to be read in order: from the big picture, to the details, to the action. Each page has filters (asset family, month, shift and more) and a navigation bar on the left.

### 1️⃣ Overview

![Overview](images/01_overview.png)

**What you see:** KPI cards (consumer energy, average daily energy, site peak demand, load factor, reliable data), monthly consumption with meter coverage, the daily trend with a 7-day moving average, **energy share by asset family**, and the **top 5 energy-consuming assets**. A summary line at the bottom names the top consumer, the idle waste and the annual saving potential.

**What it tells us:**
- Consumer energy is about **1M kWh**, with **97.72%** reliable data and a load factor of **28.9%**.
- The **Press** family alone uses **58.1%** of the energy, followed by **HVAC (20.47%)**, **Compressed Air (10.87%)** and **Utilities (6.42%)**.
- Consumption rises through the year, alongside meter coverage, which is worth remembering when comparing months.
- The top-5 chart is led by `mi_a`, the facility's **grid-connection meter**, followed by sub-distribution boards (`sb_a`, `sb_b`), a press (`p_k`) and an air extractor (`ex_b`). Supply and distribution meters measure whole sections of the plant, so they naturally read high.

### 2️⃣ Asset Deep-Dive

![Asset Deep-Dive](images/02_asset_deep_dive.png)

**What you see:** average daily energy by asset, an **efficiency scatter** (daily energy vs load factor, colored by asset family), a performance and reliability table per asset (days with data, total energy, average daily energy, energy share), and the daily energy profile of any selected asset.

**What it tells us:** the 43 assets are very unequal. The average daily energy is **8.08K kWh**, and the grid-connection meter (`mi_a`) averages about **5.5K kWh per day**. It is a supply-level meter, so it reads highest, while machine-level assets sit far below it. This page moves the analysis from "the plant" to "this machine".

### 3️⃣ Load Profile

![Load Profile](images/03_load_profile.png)

**What you see:** an **hourly demand heatmap** (day of week vs hour), the **average load curve for weekdays vs weekends**, day vs night energy split by asset family, and monthly seasonality.

**What it tells us:**
- The **site base load is 268.2 kW** and the **peak-to-base ratio is 1.47**: a fairly flat load with a large constant base.
- **29.27%** of the energy is used at **night** and **17.54%** on **weekends**.
- Average daily energy is **9.31K kWh on weekdays** vs **4.99K kWh on weekends**, so weekdays drive the load.

### 4️⃣ Waste Radar

![Waste Radar](images/04_waste_radar.png)

**What you see:** the operating-time split by machine state for each asset family, energy by machine state, the **top 10 assets by idle energy waste**, the daily idle waste trend, and an **actionable savings table** per asset (idle hours, idle energy, idle cost, saving cost). Filters for tariff, reduction and CO₂ let the scenario be changed.

**What it tells us:**
- Idle energy is only about **1.4%** of consumption (≈ **42K kWh**), yet it costs **$8,324**.
- The biggest idle consumers are `p_b`, `p_f` and `u_e`.
- Reducing idle time could save about **$4,151 per year** (≈ **6.2 tCO₂**) under the current scenario.

### 5️⃣ Data Trust

![Data Trust](images/05_data_trust.png)

**What you see:** reliable data %, unreliable energy %, low-reliability assets, average data coverage, partial windows, a **reliability and coverage bar per asset**, a **monthly reliability heatmap by asset**, and a **data quality and gap audit** table (first and last window, days with data, coverage vs expected, zero-demand %, unreliable energy %).

**What it tells us:**
- **97.72%** of the windows are reliable and the average coverage is **99.99%**, which matches the statistics published with the dataset, so the findings can be trusted.
- **3 assets** have weak data (the lowest reliability is on `sb_c` and `p_f`) and need their meters checked.
- The red cells in the heatmap mark months with no data. Many of them come from the **staged commissioning** of the meters during the year (for example `comp_a`, `comp_b` and `ex_a` only start reporting in late May 2025), not only from meter faults.

### 6️⃣ Forecasting

![Forecasting](images/06_forecasting.png)

**What you see:** the **energy consumption forecast for the next 30 days** (the shaded band at the end of the series), a **demand anomaly detection** chart over time with unusual points marked in red, and a **demand vs rated** KPI.

**What it tells us:** operations can plan ahead instead of reacting late. The forecast supports planning, and the red anomaly points show unusual demand early. Demand reaches **53.45%** of the rated demand.

---

## 🔑 Key Findings

| # | Finding | Evidence |
|---|---|---|
| 1 | **The Press dominates consumption** | 58.1% of energy, then HVAC at 20.47% |
| 2 | **Idle energy is small but expensive** | 1.4% of energy, but $8,324 in cost |
| 3 | **Weekdays drive the load** | 9.31K kWh average daily energy on weekdays vs 4.99K on weekends |
| 4 | **The load is flat with a high base** | 268.2 kW base load, peak-to-base ratio 1.47 |
| 5 | **The data is trustworthy** | 97.72% reliable windows, 99.99% coverage |

---

## ✅ Recommendations

1. **Cut Press idle:** start with `p_b` and `p_f`, the top idle consumers.
2. **Automatic shutdown:** `u_e` logged 4,098 idle hours, so schedule automatic shutdown.
3. **Capture the savings:** about **$4,151 per year** (6.2 tCO₂) at the current reduction scenario.
4. **Fix weak meters:** check `sb_c` and `p_f`, which show the lowest data reliability.
5. **Plan with forecasts:** use the 30-day forecast and the anomaly flags for planning.

---

## 🛠 Tech Stack

| Layer | Tool |
|---|---|
| Data ingestion | **Python, PyArrow** (combining partitioned files into one table) |
| Data preparation | Python, pandas |
| Storage and modeling | SQL Server (T-SQL), star schema |
| Import and transformation | Power Query |
| Calculations | DAX |
| Visualization | Power BI |

---

## 📚 Dataset and Attribution

This project is built on the following open dataset. Please cite it if you reuse the data.

> Flynn, C.; Murphy, T.; Walsh, J.; Riordan, D. **An Open Industrial Energy Dataset with Asset-Level Measurements and High-Coverage 15-Minute Aggregates from a Manufacturing Facility.** *Data* **2026**, *11*(5), 101. [https://doi.org/10.3390/data11050101](https://doi.org/10.3390/data11050101)

| | |
|---|---|
| **Paper** | [mdpi.com/2306-5729/11/5/101](https://www.mdpi.com/2306-5729/11/5/101) |
| **Dataset (Zenodo)** | [doi.org/10.5281/zenodo.19180972](https://doi.org/10.5281/zenodo.19180972) |
| **Dataset license** | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) |
| **Facility** | A medium-scale manufacturing facility (about 150 employees) in Ireland |
| **Released data** | 43 assets, 1,039,873 fifteen-minute windows (ALL-phase), 2.96 GWh measured across all metering levels |
| **Source quality statistics** | Mean data coverage 99.99%, 97.72% of windows reliable |

**What this project adds on top of the dataset:** the data combination and preparation pipeline, the SQL Server star schema, the Power BI model with DAX measures and scenario parameters, the six-page report, the findings and the recommendations.

*This project is independent. It is not affiliated with, or endorsed by, the authors of the dataset.*

> **Note on metering levels:** the dataset includes supply, distribution and consumer-level meters, so energy summed across every meter is not the site's total consumption. The paper recommends keeping this hierarchy in mind when reading aggregates.

---

## 📁 What This Repository Contains

This is a **showcase repository**. It presents the project, its method and its results.

```
.
├── README.md
├── LICENSE
└── docs/
    └── images/
        ├── 00_landing.png
        ├── 01_overview.png
        ├── 02_asset_deep_dive.png
        ├── 03_load_profile.png
        ├── 04_waste_radar.png
        ├── 05_data_trust.png
        ├── 06_forecasting.png
        ├── architecture.png
        └── data_model_erd.png
```

The source code, SQL scripts, DAX measures and the `.pbix` file are **not published here**. They are available to evaluators and potential employers **on request**.

### Interactive Dashboard 

[https://app.powerbi.com/reportEmbed?reportId=401d2b4a-1811-4c26-bd6a-378c035e632a&autoAuth=true&ctid=56c922dc-1d79-484c-84d1-8b4962fb5fbf]

---

## 📄 License and Contact

© 2026 Industrial Energy project authors. **All rights reserved.**
The original content of this repository (text, diagrams and report screenshots) is shared for viewing and evaluation only. The underlying dataset belongs to its authors under CC BY 4.0, as described above. Copying, redistribution or reuse without written permission from the authors is not allowed. See [LICENSE](LICENSE).

**Want to see the code or the Power BI file?** Reach out through the profile that owns this repository.

Built as a graduation project at **ITC**, in partnership with the **Digital Egypt Pioneers Initiative (DEPI)**.

<div align="center">

**Industrial Energy · Smarter energy decisions**

</div>
