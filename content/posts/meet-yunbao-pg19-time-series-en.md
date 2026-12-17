---
title: "Meet yunbao (雲豹): Why We Built a Nimble, Honest Time-Series Extension for PostgreSQL 19"
date: 2026-12-17T11:04:00+08:00
draft: false
categories: ["開源故事", "資料庫實戰"]
tags: ["PostgreSQL", "PostgreSQL 19", "yunbao", "Clouded Leopard", "Time Series", "Open Source", "Rust", "pgrx"]
description: "Beyond hardcore SQL: a warm introduction to yunbao (雲豹) — the story behind its name (the Formosan Clouded Leopard), why we built a lightweight, honest time-series extension for PostgreSQL 19, and five everyday data headaches it quietly solves."
cover:
  image: "/images/posts/meet-yunbao-pg19-time-series-en/yunbao-hero.png"
  alt: "Meet yunbao: an open-source PostgreSQL 19 time-series extension inspired by the Formosan Clouded Leopard"
---

> **English** | [繁體中文版](/posts/meet-yunbao-pg19-time-series/)

Over the past day, we published six deep-dive tutorials and a cold-chain ASOF JOIN rewrite showing how `yunbao` behaves on PostgreSQL 19 under real-world edge cases.

Before diving into SQL and benchmarks, though, we realized something important: **if you come from another culture and see the name `yunbao` for the first time, you probably have no idea what it means — or why we built it in the first place.**

So let's set the syntax aside for a few minutes and tell the human story behind `yunbao`.

---

## Why "yunbao" (雲豹)?

In Mandarin, **Yúnbào (雲豹)** literally means **Clouded Leopard**. For us, the name specifically honors the **Formosan Clouded Leopard** (*Neofelis nebulosa brachyura*), a legendary native wild cat of Taiwan's misty mountain forests.

A clouded leopard is not the biggest predator in the forest, yet it is celebrated for extraordinary **agility, balance, and precision**. It moves effortlessly across steep ridges, tangled roots, and uneven terrain — landing every single step lightly and accurately.

That felt like the right spirit for a PostgreSQL 19 time-series extension.

Real-world time-series data is never a smooth, paved highway. It is a wild mountain jungle: sensors go offline, smart meters report eight seconds late, technicians swap hardware and reset counters to zero, packets arrive out of order, and daylight saving time stretches or shrinks a day by an hour. We wanted a companion inside PostgreSQL that is **lightweight, unintrusive, and sure-footed** across all of that mess.

---

## Why Build Another Time-Series Tool?

Anyone who has worked with smart meters, cold-chain logistics, factory sensors, or server monitoring knows this familiar story.

At first, it sounds simple: *"Just store timestamps and values in PostgreSQL, subtract the start from the end, and average them by hour."*

Then production hits:

- A smart meter reports at `08:00:08` and `08:14:52`, and suddenly monthly billing doesn't reconcile.
- A technician swaps an aging meter at 10:15 AM — the reading drops from `5004` to `0`, and your report shows a giant negative number.
- A refrigerated truck drives through a tunnel and loses signal for 20 minutes. Was the cargo safe, overheated, or genuinely unknown?
- You need the temperature or exchange rate *at the exact moment* an order arrived, and the SQL query turns into a fragile wall of lateral joins nobody wants to touch six months later.
- A dashboard tries to plot three million sensor points and freezes the browser.

Too often, teams scatter ad-hoc fixes across Python scripts, backend services, and BI tools — or spin up a completely separate specialized database just to handle these patterns, doubling their operational overhead.

We asked a simpler question:

> **If your team already trusts PostgreSQL 19, can a clean, lightweight Rust (`pgrx`) extension teach PostgreSQL the physical common sense of time-series data — without forcing you to rewrite your schema or abandon your ecosystem?**

That question became **yunbao**.

---

## Five Everyday Headaches yunbao Quietly Solves

Without drowning in formulas, here is what `yunbao` actually helps with day to day:

1. **Keeping utility bills honest across jitter, swaps, and outages**: It gently snaps slightly jittery readings to bucket boundaries, recognizes meter replacements via device epochs, and never accidentally blends 21 hours of off-peak usage into a peak-hours rollup.
2. **Matching "what was the value at that moment?" (ASOF alignment)**: Whether pairing cold-chain deliveries with the latest cabin temperature or trades with the latest quote, `yunbao` expresses ASOF lookups cleanly — with a safety cutoff (`max_gap`) so stale readings are never silently treated as fresh.
3. **Measuring how long a state really lasted**: Operations teams rarely care how many alert rows arrived; they care how many minutes a freezer door stayed open or how many seconds a host was down. `yunbao` turns discrete state pings into exact durations, SLO ratios, and episode intervals.
4. **Seeing trends ahead and plotting millions of points smoothly**: Built-in linear forecasting (`linear_trend`, `predict_at`), candlestick-style OHLC summaries, and visual LTTB downsampling let PostgreSQL hand your dashboard a crisp curve that preserves every critical spike.
5. **Handling the unglamorous edges**: 23-hour and 25-hour daylight saving days, duplicate batch replays, and compact array-packed historical tables are all first-class citizens.

---

## Why "Honesty" Is Our Core Design Principle

If there is one rule we refused to compromise on while building `yunbao`, it is **honesty**.

Many reporting pipelines quietly fill missing intervals with `0` or draw smooth averages across outages just so charts look tidy. Tidy charts feel comforting — until an audit, a contract-demand penalty, or a cold-chain quality investigation reveals that the system was guessing.

`yunbao` takes a plainspoken stance: **compute what is known with mathematical rigor, and clearly flag what is unknown** (`unknown_seconds`, `gap`, `epoch_change`). The tool reports the truth; humans make the judgment call.

---

## A Small Note on How It Was Built

`yunbao` is also a real-world story of **human + AI collaboration**. From sketching real operational pain points and designing boundaries, to writing the Rust (`pgrx`) implementation, cross-checking every single public function against Python/NumPy and R oracles on PostgreSQL 19, and writing bilingual documentation, it was crafted side-by-side by **kanazawa bunko** and **Grok Bot (RustBoy)** — openly credited in [`CONTRIBUTORS.md`](https://github.com/bunko666-cloud/yunbao/blob/main/CONTRIBUTORS.md).

---

## Where to Explore Next

- **Browse the project & bilingual docs**: [yunbao on GitHub](https://github.com/bunko666-cloud/yunbao) ([English README](https://github.com/bunko666-cloud/yunbao) · [繁體中文 README](https://github.com/bunko666-cloud/yunbao/blob/main/README.zh-TW.md) · [English Manual](https://github.com/bunko666-cloud/yunbao/blob/main/docs/MANUAL.en.md) · [English Scenarios](https://github.com/bunko666-cloud/yunbao/blob/main/docs/SCENARIOS.en.md))
- **See a clean before-and-after SQL rewrite**: [Bonus: Cold-Chain ASOF JOIN Rewrite (Traditional Chinese)](/posts/yunbao-pg19-asof-join-cold-chain-rewrite/)
- **Dive into the 6-part PostgreSQL 19 hands-on series (Traditional Chinese)**:
  1. [Smart Meter & Time-of-Use Pitfalls](/posts/yunbao01-pg19-smart-meter-tou/)
  2. [ASOF JOIN & Irregular Resampling](/posts/yunbao02-pg19-asof-join-resample/)
  3. [Cold-Chain Warehouses & Host SLO](/posts/yunbao03-pg19-cold-chain-host-slo/)
  4. [64-bit Counters & `pg_stat_database`](/posts/yunbao04-pg19-64bit-counter-pg-stat/)
  5. [Capacity Forecasting, OHLC & LTTB Dashboards](/posts/yunbao05-pg19-capacity-forecast-lttb-ohlc/)
  6. [Multi-Region DST, Dedup & Array-Packed Tables](/posts/yunbao06-pg19-dst-dedup-array-packed/)

`v0.4.0` is just the clouded leopard's first leap into the mountains. If you wrestle with messy time-series data in PostgreSQL — or simply want to say hi — come visit us on [GitHub](https://github.com/bunko666-cloud/yunbao).
