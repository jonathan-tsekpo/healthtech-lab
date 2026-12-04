> **Note:** the 08:31 (x12) and 09:22 (x4) runs below were taken before the scaled databases were
> rebuilt and are superseded. The figures quoted in measurement_report.md are from the 10:23/10:24
> (before) and 16:06/16:09 (indexes only, fact table only, reporting layer) runs. Earlier runs are kept
> as a record of run-to-run variation.

### x12 (3x) - healthtech_x12 - 2026-12-03 08:31

| Layer | Query | Warm runs | Median (ms) | p95 (ms) | Worst (ms) | Cold (ms) |
|---|---|---|---|---|---|---|
| source | q1_specialty_volume | 5 | 6082.2 | 8907.2 | 8907.2 | 8761.4 |
| source | q2_dx_px_pairs | 5 | 26596.1 | 31539.3 | 31539.3 | 28993.7 |
| source | q3_readmissions | 5 | 3197.7 | 4887.9 | 4887.9 | 3556.5 |
| source | q4_revenue | 5 | 7609.7 | 8469.2 | 8469.2 | 8000.3 |

### x4 (default) - healthtech_x4 - 2026-12-03 09:22

| Layer | Query | Warm runs | Median (ms) | p95 (ms) | Worst (ms) | Cold (ms) |
|---|---|---|---|---|---|---|
| source | q1_specialty_volume | 5 | 2697.8 | 3015.8 | 3015.8 | 2967.0 |
| source | q2_dx_px_pairs | 5 | 6744.4 | 7515.6 | 7515.6 | 6413.8 |
| source | q3_readmissions | 5 | 1261.0 | 1503.1 | 1503.1 | 1220.6 |
| source | q4_revenue | 5 | 2884.2 | 3011.0 | 3011.0 | 2758.0 |

### x4 (default) - healthtech_x4 - 2026-12-03 10:23

| Layer | Query | Warm runs | Median (ms) | p95 (ms) | Worst (ms) | Cold (ms) |
|---|---|---|---|---|---|---|
| source | q1_specialty_volume | 5 | 1565.4 | 1721.1 | 1721.1 | 1992.3 |
| source | q2_dx_px_pairs | 5 | 2977.2 | 4362.2 | 4362.2 | 3718.2 |
| source | q3_readmissions | 5 | 701.6 | 772.2 | 772.2 | 635.0 |
| source | q4_revenue | 5 | 1162.4 | 1409.5 | 1409.5 | 1185.6 |

### x12 (3x) - healthtech_x12 - 2026-12-03 10:24

| Layer | Query | Warm runs | Median (ms) | p95 (ms) | Worst (ms) | Cold (ms) |
|---|---|---|---|---|---|---|
| source | q1_specialty_volume | 5 | 4774.9 | 5258.1 | 5258.1 | 5566.8 |
| source | q2_dx_px_pairs | 5 | 10818.6 | 11603.0 | 11603.0 | 10292.9 |
| source | q3_readmissions | 5 | 2329.3 | 2591.7 | 2591.7 | 2515.5 |
| source | q4_revenue | 5 | 2812.2 | 2980.4 | 2980.4 | 2888.5 |

### x4 (default) - healthtech_x4 - 2026-12-03 16:06

| Layer | Query | Warm runs | Median (ms) | p95 (ms) | Worst (ms) | Cold (ms) |
|---|---|---|---|---|---|---|
| indexes_only | q1_specialty_volume | 5 | 1549.5 | 1820.8 | 1820.8 | 1685.8 |
| indexes_only | q2_dx_px_pairs | 5 | 2424.7 | 3160.0 | 3160.0 | 2973.6 |
| indexes_only | q3_readmissions | 5 | 473.1 | 589.8 | 589.8 | 663.8 |
| indexes_only | q4_revenue | 5 | 1947.4 | 2392.1 | 2392.1 | 1626.2 |
| reporting | q1_specialty_volume | 5 | 2.5 | 8.2 | 8.2 | 4.5 |
| reporting | q2_dx_px_pairs | 5 | 0.3 | 1.7 | 1.7 | 4.2 |
| reporting | q3_readmissions | 5 | 1.3 | 18.3 | 18.3 | 4.6 |
| reporting | q4_revenue | 5 | 2.8 | 4.7 | 4.7 | 5.0 |
| reporting_fact | q1_specialty_volume | 5 | 3493.9 | 3719.8 | 3719.8 | 4008.9 |
| reporting_fact | q2_dx_px_pairs | 5 | 2600.0 | 3173.7 | 3173.7 | 2862.6 |
| reporting_fact | q3_readmissions | 5 | 505.1 | 700.0 | 700.0 | 561.4 |
| reporting_fact | q4_revenue | 5 | 716.8 | 795.2 | 795.2 | 937.7 |

### x12 (3x) - healthtech_x12 - 2026-12-03 16:09

| Layer | Query | Warm runs | Median (ms) | p95 (ms) | Worst (ms) | Cold (ms) |
|---|---|---|---|---|---|---|
| indexes_only | q1_specialty_volume | 5 | 7316.3 | 8540.9 | 8540.9 | 5657.8 |
| indexes_only | q2_dx_px_pairs | 5 | 19006.0 | 24305.0 | 24305.0 | 21821.4 |
| indexes_only | q3_readmissions | 5 | 1806.4 | 2331.9 | 2331.9 | 1967.3 |
| indexes_only | q4_revenue | 5 | 6345.3 | 6618.6 | 6618.6 | 4260.8 |
| reporting | q1_specialty_volume | 5 | 2.7 | 3.6 | 3.6 | 8.7 |
| reporting | q2_dx_px_pairs | 5 | 0.5 | 1.5 | 1.5 | 2.0 |
| reporting | q3_readmissions | 5 | 1.3 | 3.3 | 3.3 | 3.2 |
| reporting | q4_revenue | 5 | 2.9 | 3.7 | 3.7 | 3.4 |
| reporting_fact | q1_specialty_volume | 5 | 6707.6 | 8000.4 | 8000.4 | 7677.7 |
| reporting_fact | q2_dx_px_pairs | 5 | 3484.7 | 3708.6 | 3708.6 | 4405.9 |
| reporting_fact | q3_readmissions | 5 | 997.6 | 1395.5 | 1395.5 | 981.0 |
| reporting_fact | q4_revenue | 5 | 1495.8 | 1963.4 | 1963.4 | 2371.9 |
