
$BaseUrl = "https://solar-cloudflare-api.amaliasyifa657.workers.dev"
$DeviceId = "solar-001"

$Tests = @(
    @{
        Name = "Status Perangkat"
        Path = "/api/v1/devices/$DeviceId/status"
    },
    @{
        Name = "Data Terbaru Dashboard"
        Path = "/api/v1/monitoring/latest?device_id=$DeviceId"
    },
    @{
        Name = "Ringkasan Dashboard"
        Path = "/api/v1/monitoring/daily-summary?device_id=$DeviceId"
    },
    @{
        Name = "Data Monitoring"
        Path = "/api/v1/monitoring/history?device_id=$DeviceId&limit=100"
    },
    @{
        Name = "Prediksi Energi"
        Path = "/api/v1/ai/predictions/latest?device_id=$DeviceId"
    },
    @{
        Name = "Riwayat Energi"
        Path = "/api/v1/monitoring/daily-history?device_id=$DeviceId&days=7"
    }
)

Write-Host ""
Write-Host "======================================"
Write-Host " SOLAR ENERGY MONITORING - API QA"
Write-Host "======================================"

$Passed = 0
$Failed = 0

foreach ($Test in $Tests) {
    $Url = "$BaseUrl$($Test.Path)"

    Write-Host ""
    Write-Host "Memeriksa: $($Test.Name)"

    try {
        $Response = Invoke-WebRequest `
            -Uri $Url `
            -Method GET `
            -Headers @{ Accept = "application/json" } `
            -TimeoutSec 20 `
            -UseBasicParsing

        if ($Response.StatusCode -eq 200) {
            Write-Host "PASS - HTTP $($Response.StatusCode)" -ForegroundColor Green
            $Passed++
        }
        else {
            Write-Host "FAIL - HTTP $($Response.StatusCode)" -ForegroundColor Red
            $Failed++
        }
    }
    catch {
        $Status = "Tidak diketahui"

        if ($_.Exception.Response) {
            $Status = [int]$_.Exception.Response.StatusCode
        }

        # Endpoint prediksi boleh 404 jika belum ada prediksi.
        if (
            $Test.Name -eq "Prediksi Energi" -and
            $Status -eq 404
        ) {
            Write-Host "INFO - HTTP 404, periksa kode respons prediksi" -ForegroundColor Yellow
            $Passed++
        }
        else {
            Write-Host "FAIL - HTTP $Status" -ForegroundColor Red
            Write-Host $_.Exception.Message
            $Failed++
        }
    }
}

Write-Host ""
Write-Host "======================================"
Write-Host " HASIL PENGUJIAN API"
Write-Host "======================================"
Write-Host "PASS : $Passed" -ForegroundColor Green
Write-Host "FAIL : $Failed" -ForegroundColor Red
Write-Host "TOTAL: $($Passed + $Failed)"

if ($Failed -gt 0) {
    exit 1
}
