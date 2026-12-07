
-- =====================================================
-- DATA PENGUJIAN AI WORKER - D1 LOKAL
-- Periode: 23-29 November 2026
-- Perangkat: solar-001
-- =====================================================

-- 1. Mendaftarkan perangkat pengujian
INSERT OR IGNORE INTO devices (
    device_id,
    device_name,
    location,
    install_date
)
VALUES (
    'solar-001',
    'Solar AI Local Test',
    'Local Testing',
    '2026-11-23'
);

-- 2. Membuat 1440 pembacaan per hari selama 7 hari
WITH RECURSIVE minute_index(n) AS (
    SELECT 0

    UNION ALL

    SELECT n + 1
    FROM minute_index
    WHERE n < 10079
)

INSERT OR IGNORE INTO sensor_readings (
    device_id,
    reading_date,
    document_id,
    reading_id,
    timestamp,
    timestamp_ms,
    voltage_v,
    current_a,
    power_w,
    energy_wh,
    interval_seconds
)

SELECT
    'solar-001',

    date(
        '2026-11-23',
        '+' || CAST(n / 1440 AS INTEGER) || ' days'
    ),

    printf('test-ai-%05d', n),
    printf('test-ai-%05d', n),

    strftime(
        '%Y-%m-%dT%H:%M:%SZ',
        '2026-11-22 17:00:00',
        '+' || n || ' minutes'
    ),

    (
        strftime('%s', '2026-11-22 17:00:00')
        + n * 60
    ) * 1000,

    5.0,
    0.0012,
    0.006,

    (
        CASE CAST(n / 1440 AS INTEGER)
            WHEN 0 THEN 0.151388632
            WHEN 1 THEN 0.146280658
            WHEN 2 THEN 0.146383340
            WHEN 3 THEN 0.148415873
            WHEN 4 THEN 0.148470610
            WHEN 5 THEN 0.143350697
            WHEN 6 THEN 0.143812710
        END
    ) / 1440.0,

    60

FROM minute_index;
