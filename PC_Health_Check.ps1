################################################################################
#  PC / LAPTOP HEALTH CHECK - ALL IN ONE
#  Cong cu kiem tra toan dien suc khoe PC/Laptop truoc khi mua may cu
#  Chay tren Windows 10/11, PowerShell 5.1 (mac dinh co san tren Windows)
################################################################################

try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}
try { $OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

$Global:Results = @()
$Global:ScanStartTime = Get-Date

#region ============== ELEVATION (QUYEN ADMINISTRATOR) ==============
function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($id)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-IsAdmin)) {
    Write-Host "Script can quyen Administrator de kiem tra chuyen sau (SMART, Battery report, Event Log...)." -ForegroundColor Yellow
    Write-Host "Dang yeu cau nang quyen (se co popup UAC)..." -ForegroundColor Yellow
    try {
        Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    } catch {
        Write-Host "Ban da tu choi cap quyen Admin, hoac co loi xay ra. Mot so muc se khong doc duoc day du." -ForegroundColor Red
        Read-Host "Nhan Enter de dong"
    }
    exit
}
#endregion

#region ============== HELPER FUNCTIONS ==============
function Write-Section($title) {
    Write-Host ""
    Write-Host "===============================================================" -ForegroundColor DarkCyan
    Write-Host " $title" -ForegroundColor Cyan
    Write-Host "===============================================================" -ForegroundColor DarkCyan
}

function Add-Result {
    param(
        [string]$Category,
        [string]$Item,
        [ValidateSet('PASS','WARN','FAIL','INFO')]
        [string]$Status,
        [string]$Detail,
        [double]$Score = 0,
        [double]$MaxScore = 0
    )
    $obj = [PSCustomObject]@{
        Category = $Category
        Item     = $Item
        Status   = $Status
        Detail   = $Detail
        Score    = $Score
        MaxScore = $MaxScore
    }
    $Global:Results += $obj

    $color = switch ($Status) {
        'PASS' { 'Green' }
        'WARN' { 'Yellow' }
        'FAIL' { 'Red' }
        'INFO' { 'Gray' }
        default { 'White' }
    }
    Write-Host ("  [{0,-4}] {1}: {2}" -f $Status, $Item, $Detail) -ForegroundColor $color
}

function Esc([string]$s) {
    if ($null -eq $s) { return "" }
    return ($s.ToString() -replace '&','&amp;' -replace '<','&lt;' -replace '>','&gt;')
}
#endregion

#region ============== CHECK: SYSTEM INFO ==============
function Check-SystemInfo {
    Write-Section "THONG TIN HE THONG (de doi chieu voi tem/listing cua nguoi ban)"
    try {
        $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
        $bios = Get-CimInstance Win32_BIOS -ErrorAction SilentlyContinue
        $board = Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue

        Add-Result -Category 'He thong' -Item 'Hang / Model' -Status 'INFO' -Detail "$($cs.Manufacturer) - $($cs.Model)"
        if ($bios) {
            Add-Result -Category 'He thong' -Item 'Serial Number (BIOS)' -Status 'INFO' -Detail "$($bios.SerialNumber) -- QUAN TRONG: so nay phai khop voi tem duoi day may"
            Add-Result -Category 'He thong' -Item 'BIOS Version' -Status 'INFO' -Detail "$($bios.SMBIOSBIOSVersion) (Ngay phat hanh: $($bios.ReleaseDate))"
        }
        if ($board) {
            Add-Result -Category 'He thong' -Item 'Mainboard' -Status 'INFO' -Detail "$($board.Manufacturer) $($board.Product)"
        }
        $typeText = switch ($cs.PCSystemType) {
            1 { 'Desktop' }
            2 { 'Laptop / Mobile' }
            default { "Khac (code $($cs.PCSystemType))" }
        }
        Add-Result -Category 'He thong' -Item 'Loai may' -Status 'INFO' -Detail $typeText
    } catch {
        Add-Result -Category 'He thong' -Item 'Loi doc thong tin he thong' -Status 'WARN' -Detail $_.Exception.Message
    }
}
#endregion

#region ============== CHECK: OS & LICENSE ==============
function Check-OS {
    Write-Section "HE DIEU HANH & BAN QUYEN (LICENSE)"
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        $uptime = (Get-Date) - $os.LastBootUpTime
        Add-Result -Category 'OS' -Item 'Phien ban' -Status 'INFO' -Detail "$($os.Caption) - Build $($os.BuildNumber) - $($os.OSArchitecture)"
        Add-Result -Category 'OS' -Item 'Ngay cai dat' -Status 'INFO' -Detail "$($os.InstallDate)"
        Add-Result -Category 'OS' -Item 'Uptime hien tai' -Status 'INFO' -Detail ("{0} ngay {1} gio (uptime qua thap co the la may vua duoc cai lai/reset truoc khi ban)" -f $uptime.Days, $uptime.Hours)
    } catch {
        Add-Result -Category 'OS' -Item 'Loi doc OS' -Status 'WARN' -Detail $_.Exception.Message
    }

    try {
        $lic = Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($lic) {
            $statusMap = @{0='Chua kich hoat';1='Da kich hoat (Licensed)';2='Grace period (OOB)';3='Grace period (OOT)';4='Non-Genuine Grace';5='Notification';6='Extended Grace'}
            $statusText = $statusMap[[int]$lic.LicenseStatus]
            if ($lic.LicenseStatus -eq 1) {
                Add-Result -Category 'OS' -Item 'Kich hoat Windows' -Status 'PASS' -Detail "$statusText - Kenh: $($lic.ProductKeyChannel)" -Score 7 -MaxScore 7
            } else {
                Add-Result -Category 'OS' -Item 'Kich hoat Windows' -Status 'FAIL' -Detail "$statusText -- CANH BAO: Windows CHUA duoc kich hoat hop le, co the la ban crack/loi/Windows se bi khoa tinh nang sau nay!" -Score 0 -MaxScore 7
            }
        } else {
            Add-Result -Category 'OS' -Item 'Kich hoat Windows' -Status 'WARN' -Detail "Khong xac dinh duoc trang thai license" -Score 3 -MaxScore 7
        }
    } catch {
        Add-Result -Category 'OS' -Item 'Kich hoat Windows' -Status 'WARN' -Detail "Loi kiem tra license: $($_.Exception.Message)" -Score 3 -MaxScore 7
    }

    try {
        $oemKey = (Get-CimInstance SoftwareLicensingService -ErrorAction SilentlyContinue).OA3xOriginalProductKey
        if ($oemKey) {
            Add-Result -Category 'OS' -Item 'OEM Key gan trong BIOS' -Status 'INFO' -Detail "Co OEM key: $oemKey (day la dau hieu Windows ban quyen di theo may tu hang)"
        } else {
            Add-Result -Category 'OS' -Item 'OEM Key gan trong BIOS' -Status 'INFO' -Detail "Khong co OEM key trong BIOS (co the la Retail/Volume key cai tay, hoac may khong co Windows OEM goc)"
        }
    } catch {}

    try {
        $officeLic = Get-CimInstance SoftwareLicensingProduct -ErrorAction SilentlyContinue | Where-Object { $_.PartialProductKey -and $_.Name -match 'Office|Microsoft 365' } | Select-Object -First 1
        if ($officeLic) {
            $st = if ($officeLic.LicenseStatus -eq 1) { 'Da kich hoat' } else { 'CHUA kich hoat' }
            Add-Result -Category 'OS' -Item 'Microsoft Office' -Status 'INFO' -Detail "$($officeLic.Name) - $st"
        }
    } catch {}
}
#endregion

#region ============== CHECK: CPU ==============
function Check-CPU {
    Write-Section "CPU"
    try {
        $cpus = Get-CimInstance Win32_Processor -ErrorAction Stop
        foreach ($c in $cpus) {
            Add-Result -Category 'CPU' -Item 'Ten CPU' -Status 'INFO' -Detail ($c.Name -replace '\s+',' ').Trim()
            Add-Result -Category 'CPU' -Item 'Nhan / Luong' -Status 'INFO' -Detail "$($c.NumberOfCores) nhan / $($c.NumberOfLogicalProcessors) luong"
            Add-Result -Category 'CPU' -Item 'Xung nhip' -Status 'INFO' -Detail "Base/Boost theo BIOS: $($c.MaxClockSpeed) MHz | Hien tai: $($c.CurrentClockSpeed) MHz"

            $loadPct = $c.LoadPercentage
            if ($null -ne $loadPct) {
                if ($loadPct -lt 70) {
                    Add-Result -Category 'CPU' -Item 'Tai CPU luc idle' -Status 'PASS' -Detail "$loadPct% - binh thuong" -Score 7 -MaxScore 7
                } else {
                    Add-Result -Category 'CPU' -Item 'Tai CPU luc idle' -Status 'WARN' -Detail "$loadPct% - cao bat thuong khi dang ranh, co the co tien trinh la chay ngam" -Score 3 -MaxScore 7
                }
            }
        }
    } catch {
        Add-Result -Category 'CPU' -Item 'Loi doc CPU' -Status 'FAIL' -Detail $_.Exception.Message -Score 0 -MaxScore 7
    }
}

function Test-CPUStress {
    param([int]$DurationSeconds = 15)
    Write-Section "STRESS TEST CPU (kiem tra throttling / qua nhiet)"
    Write-Host "  Dang chay tai nang tren tat ca luong CPU trong $DurationSeconds giay, quat se chay to tam thoi..." -ForegroundColor Yellow

    try {
        $cores = (Get-CimInstance Win32_ComputerSystem).NumberOfLogicalProcessors
        if (-not $cores -or $cores -lt 1) { $cores = 4 }
        $jobs = @()
        for ($i = 0; $i -lt $cores; $i++) {
            $jobs += Start-Job -ScriptBlock {
                $endTime = (Get-Date).AddSeconds($using:DurationSeconds)
                while ((Get-Date) -lt $endTime) {
                    $x = 0
                    for ($j = 0; $j -lt 500000; $j++) { $x = [math]::Sqrt($j) * [math]::Sin($j) }
                }
            }
        }

        Start-Sleep -Seconds ([math]::Max($DurationSeconds - 2, 1))
        $clockDuring = (Get-CimInstance Win32_Processor | Select-Object -First 1).CurrentClockSpeed

        $thermal = $null
        try { $thermal = Get-CimInstance -Namespace "root/wmi" -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction SilentlyContinue | Select-Object -First 1 } catch {}
        if ($thermal -and $thermal.CurrentTemperature) {
            $tempC = [math]::Round(($thermal.CurrentTemperature / 10) - 273.15, 1)
            $tStatus = if ($tempC -lt 85) { 'PASS' } elseif ($tempC -lt 95) { 'WARN' } else { 'FAIL' }
            Add-Result -Category 'Stress Test' -Item 'Nhiet do khi tai nang' -Status $tStatus -Detail "$tempC C"
        }

        Wait-Job -Job $jobs -Timeout ($DurationSeconds + 10) | Out-Null
        Remove-Job -Job $jobs -Force -ErrorAction SilentlyContinue

        $maxClock = (Get-CimInstance Win32_Processor | Select-Object -First 1).MaxClockSpeed
        if ($maxClock -gt 0 -and $clockDuring -gt 0) {
            $ratio = $clockDuring / $maxClock
            if ($ratio -ge 0.85) {
                Add-Result -Category 'Stress Test' -Item 'Throttling' -Status 'PASS' -Detail "Xung khi tai nang: $clockDuring MHz / $maxClock MHz - on dinh"
            } else {
                Add-Result -Category 'Stress Test' -Item 'Throttling' -Status 'WARN' -Detail "Xung khi tai nang: $clockDuring MHz / $maxClock MHz - giam nhieu, co the do tan nhiet yeu hoac keo tan nhiet da kho"
            }
        }
        Write-Host "  Hoan tat stress test." -ForegroundColor Green
    } catch {
        Add-Result -Category 'Stress Test' -Item 'Loi stress test' -Status 'WARN' -Detail $_.Exception.Message
    }
}
#endregion

#region ============== CHECK: RAM ==============
function Check-RAM {
    Write-Section "RAM"
    try {
        $ramModules = Get-CimInstance Win32_PhysicalMemory -ErrorAction Stop
        $totalGB = [math]::Round(($ramModules | Measure-Object -Property Capacity -Sum).Sum / 1GB, 1)
        $arr = Get-CimInstance Win32_PhysicalMemoryArray -ErrorAction SilentlyContinue | Select-Object -First 1
        $slotsUsed = $ramModules.Count
        $slotsTotal = if ($arr) { $arr.MemoryDevices } else { '?' }

        Add-Result -Category 'RAM' -Item 'Tong dung luong' -Status 'INFO' -Detail "$totalGB GB ($slotsUsed / $slotsTotal khe dang dung)"

        $i = 1
        $speedIssue = $false
        foreach ($m in $ramModules) {
            $capGB = [math]::Round($m.Capacity / 1GB, 1)
            $pn = if ($m.PartNumber) { $m.PartNumber.Trim() } else { 'N/A' }
            Add-Result -Category 'RAM' -Item "Khe $i ($($m.DeviceLocator))" -Status 'INFO' -Detail "$capGB GB - $($m.Manufacturer) - Rated: $($m.Speed) MHz - Dang chay: $($m.ConfiguredClockSpeed) MHz - Part: $pn"
            if ($m.ConfiguredClockSpeed -gt 0 -and $m.Speed -gt 0 -and $m.ConfiguredClockSpeed -lt ($m.Speed * 0.9)) {
                $speedIssue = $true
            }
            $i++
        }

        if ($slotsUsed -eq 1 -and $slotsTotal -ne '?' -and $slotsTotal -gt 1) {
            Add-Result -Category 'RAM' -Item 'Kenh RAM (Channel)' -Status 'WARN' -Detail "Chi dung 1 thanh RAM (Single Channel) - hieu nang RAM/do hoa se thap hon Dual Channel" -Score 5 -MaxScore 8
        } else {
            Add-Result -Category 'RAM' -Item 'Kenh RAM (Channel)' -Status 'PASS' -Detail "Dang dung $slotsUsed thanh" -Score 8 -MaxScore 8
        }

        if ($speedIssue) {
            Add-Result -Category 'RAM' -Item 'Toc do RAM' -Status 'WARN' -Detail "RAM dang chay thap hon toc do rated - co the do cau hinh BIOS, khong anh huong nghiem trong"
        }
    } catch {
        Add-Result -Category 'RAM' -Item 'Loi doc RAM' -Status 'FAIL' -Detail $_.Exception.Message -Score 0 -MaxScore 8
    }
}
#endregion

#region ============== CHECK: STORAGE ==============
function Test-DiskSpeed {
    try {
        $testFile = Join-Path $env:TEMP "disk_speed_test_$([guid]::NewGuid().ToString('N').Substring(0,6)).tmp"
        $sizeMB = 200
        $data = New-Object byte[] ($sizeMB * 1MB)
        (New-Object Random).NextBytes($data)

        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        [System.IO.File]::WriteAllBytes($testFile, $data)
        $sw.Stop()
        $writeSpeed = [math]::Round($sizeMB / $sw.Elapsed.TotalSeconds, 1)

        $sw.Restart()
        $null = [System.IO.File]::ReadAllBytes($testFile)
        $sw.Stop()
        $readSpeed = [math]::Round($sizeMB / $sw.Elapsed.TotalSeconds, 1)

        Remove-Item $testFile -Force -ErrorAction SilentlyContinue

        $speedStatus = if ($writeSpeed -gt 150) { 'PASS' } elseif ($writeSpeed -gt 50) { 'WARN' } else { 'FAIL' }
        $sc = if ($writeSpeed -gt 150) { 7 } elseif ($writeSpeed -gt 50) { 4 } else { 0 }
        Add-Result -Category 'Storage' -Item 'Toc do ghi (uoc luong)' -Status $speedStatus -Detail "$writeSpeed MB/s (test ghi 200MB)" -Score $sc -MaxScore 7
        Add-Result -Category 'Storage' -Item 'Toc do doc (uoc luong)' -Status 'INFO' -Detail "$readSpeed MB/s (so co the cao hon thuc te do bi cache RAM, chi mang tinh tham khao)"

        if ($writeSpeed -lt 30) {
            Add-Result -Category 'Storage' -Item 'CANH BAO dung luong/toc do o dia' -Status 'WARN' -Detail "Toc do qua thap bat thuong - nen dung them CrystalDiskInfo/CrystalDiskMark hoac H2testw de kiem tra xem o co bi lam gia dung luong (fake capacity) hay khong"
        }
    } catch {
        Add-Result -Category 'Storage' -Item 'Loi test toc do' -Status 'WARN' -Detail $_.Exception.Message
    }
}

function Check-Storage {
    Write-Section "O CUNG / SSD (SMART, dung luong, toc do)"
    try {
        $disks = Get-PhysicalDisk -ErrorAction Stop
        foreach ($d in $disks) {
            $sizeGB = [math]::Round($d.Size / 1GB, 0)
            Add-Result -Category 'Storage' -Item "$($d.FriendlyName)" -Status 'INFO' -Detail "$sizeGB GB - Loai: $($d.MediaType) - Bus: $($d.BusType)"

            $status = switch ("$($d.HealthStatus)") {
                'Healthy'   { 'PASS' }
                'Warning'   { 'WARN' }
                'Unhealthy' { 'FAIL' }
                default     { 'INFO' }
            }
            $sc = switch ("$($d.HealthStatus)") {
                'Healthy'   { 6 }
                'Warning'   { 3 }
                'Unhealthy' { 0 }
                default     { 4 }
            }
            Add-Result -Category 'Storage' -Item "Tinh trang SMART - $($d.FriendlyName)" -Status $status -Detail "HealthStatus: $($d.HealthStatus)" -Score $sc -MaxScore 6

            try {
                $rel = Get-StorageReliabilityCounter -PhysicalDisk $d -ErrorAction SilentlyContinue
                if ($rel) {
                    if ($null -ne $rel.Wear) {
                        $wearStatus = if ($rel.Wear -lt 50) { 'PASS' } elseif ($rel.Wear -lt 80) { 'WARN' } else { 'FAIL' }
                        Add-Result -Category 'Storage' -Item "Hao mon SSD (Wear) - $($d.FriendlyName)" -Status $wearStatus -Detail "$($rel.Wear)% wear leveling"
                    }
                    if ($rel.Temperature) {
                        Add-Result -Category 'Storage' -Item "Nhiet do o dia - $($d.FriendlyName)" -Status 'INFO' -Detail "$($rel.Temperature) C"
                    }
                    if ($rel.ReadErrorsUncorrected -gt 0 -or $rel.WriteErrorsUncorrected -gt 0) {
                        Add-Result -Category 'Storage' -Item "Loi doc/ghi - $($d.FriendlyName)" -Status 'FAIL' -Detail "Read errors: $($rel.ReadErrorsUncorrected), Write errors: $($rel.WriteErrorsUncorrected)"
                    }
                }
            } catch {}
        }

        $volumes = Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' }
        foreach ($v in $volumes) {
            $totalGB = [math]::Round($v.Size / 1GB, 1)
            $freeGB = [math]::Round($v.SizeRemaining / 1GB, 1)
            $pctFree = if ($v.Size -gt 0) { [math]::Round(($v.SizeRemaining / $v.Size) * 100, 0) } else { 0 }
            $st = if ($pctFree -gt 15) { 'PASS' } elseif ($pctFree -gt 5) { 'WARN' } else { 'FAIL' }
            Add-Result -Category 'Storage' -Item "Dung luong trong o $($v.DriveLetter):" -Status $st -Detail "$freeGB GB trong / $totalGB GB ($pctFree% trong)"
        }

        Test-DiskSpeed
    } catch {
        Add-Result -Category 'Storage' -Item 'Loi doc Storage' -Status 'FAIL' -Detail $_.Exception.Message -Score 0 -MaxScore 13
    }
}
#endregion

#region ============== CHECK: GPU ==============
function Check-GPU {
    Write-Section "GPU / CARD MAN HINH"
    try {
        $gpus = Get-CimInstance Win32_VideoController -ErrorAction Stop
        foreach ($g in $gpus) {
            $vramGB = if ($g.AdapterRAM -and $g.AdapterRAM -gt 0) { [math]::Round($g.AdapterRAM / 1GB, 2) } else { "N/A" }
            Add-Result -Category 'GPU' -Item $g.Name -Status 'INFO' -Detail "VRAM: $vramGB GB - Driver: $($g.DriverVersion) ($($g.DriverDate)) - Do phan giai hien tai: $($g.CurrentHorizontalResolution)x$($g.CurrentVerticalResolution)@$($g.CurrentRefreshRate)Hz"

            $okStatus = if ("$($g.Status)" -eq 'OK') { 'PASS' } else { 'WARN' }
            $sc = if ("$($g.Status)" -eq 'OK') { 5 } else { 2 }
            Add-Result -Category 'GPU' -Item "Trang thai driver - $($g.Name)" -Status $okStatus -Detail "Status: $($g.Status)" -Score $sc -MaxScore 5
        }
    } catch {
        Add-Result -Category 'GPU' -Item 'Loi doc GPU' -Status 'FAIL' -Detail $_.Exception.Message -Score 0 -MaxScore 5
    }
}
#endregion

#region ============== CHECK: BATTERY ==============
function Check-Battery {
    Write-Section "PIN (BATTERY HEALTH)"
    try {
        $battPresent = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
        if (-not $battPresent) {
            Add-Result -Category 'Battery' -Item 'Pin' -Status 'INFO' -Detail "May khong co pin (Desktop PC) - bo qua muc nay"
            return
        }

        Add-Result -Category 'Battery' -Item 'Phan tram pin hien tai' -Status 'INFO' -Detail "$($battPresent.EstimatedChargeRemaining)%"

        $reportPath = Join-Path $env:TEMP "battery_report_$([guid]::NewGuid().ToString('N').Substring(0,6)).html"
        try { powercfg /batteryreport /output "$reportPath" 2>$null | Out-Null } catch {}
        Start-Sleep -Milliseconds 600

        if (Test-Path $reportPath) {
            $content = Get-Content $reportPath -Raw -ErrorAction SilentlyContinue
            $designMatch = [regex]::Match($content, '(?is)DESIGN CAPACITY.*?(\d[\d,]*)\s*mWh')
            $fullMatch   = [regex]::Match($content, '(?is)FULL CHARGE CAPACITY.*?(\d[\d,]*)\s*mWh')
            $cycleMatch  = [regex]::Match($content, '(?is)CYCLE COUNT.*?(\d[\d,]+)')

            if ($designMatch.Success -and $fullMatch.Success) {
                $design = [double]($designMatch.Groups[1].Value -replace ',','')
                $full   = [double]($fullMatch.Groups[1].Value -replace ',','')
                if ($design -gt 0) {
                    $healthPct = [math]::Round(($full / $design) * 100, 1)
                    $status = if ($healthPct -ge 80) { 'PASS' } elseif ($healthPct -ge 60) { 'WARN' } else { 'FAIL' }
                    $sc = if ($healthPct -ge 80) { 15 } elseif ($healthPct -ge 60) { 8 } elseif ($healthPct -ge 40) { 3 } else { 0 }
                    Add-Result -Category 'Battery' -Item 'Do chai pin (Battery Health)' -Status $status -Detail "Design Capacity: $($design.ToString('N0')) mWh | Full Charge Capacity: $($full.ToString('N0')) mWh | Suc khoe pin: $healthPct%" -Score $sc -MaxScore 15
                }
            } else {
                Add-Result -Category 'Battery' -Item 'Do chai pin' -Status 'WARN' -Detail "Khong doc duoc du lieu capacity tu battery report" -Score 5 -MaxScore 15
            }

            if ($cycleMatch.Success) {
                Add-Result -Category 'Battery' -Item 'So lan sac (Cycle Count)' -Status 'INFO' -Detail "$($cycleMatch.Groups[1].Value) lan (chi co tren mot so phien ban Windows 11 moi)"
            }

            Remove-Item $reportPath -Force -ErrorAction SilentlyContinue
        } else {
            Add-Result -Category 'Battery' -Item 'Battery Report' -Status 'WARN' -Detail "Khong tao duoc battery report - co the thu chay lenh 'powercfg /batteryreport' thu cong trong CMD admin" -Score 5 -MaxScore 15
        }

        $battStatusMap = @{1='Discharging';2='AC + gan day';3='Da sac day / dang chay AC';4='Pin yeu (Low)';5='Pin rat yeu (Critical)';6='Dang sac';7='Dang sac - muc cao';8='Dang sac - muc thap';9='Dang sac - Critical';10='Khong xac dinh';11='Khong co pin (chay AC)'}
        $bs = $battStatusMap[[int]$battPresent.BatteryStatus]
        if ($bs) { Add-Result -Category 'Battery' -Item 'Trang thai' -Status 'INFO' -Detail $bs }
    } catch {
        Add-Result -Category 'Battery' -Item 'Loi doc Battery' -Status 'WARN' -Detail $_.Exception.Message -Score 5 -MaxScore 15
    }
}
#endregion

#region ============== CHECK: TEMPERATURE ==============
function Check-Temperature {
    Write-Section "NHIET DO (THERMAL)"
    try {
        $thermalZones = Get-CimInstance -Namespace "root/wmi" -ClassName MSAcpi_ThermalZoneTemperature -ErrorAction SilentlyContinue
        if ($thermalZones) {
            $i = 1
            foreach ($tz in $thermalZones) {
                $tempC = [math]::Round(($tz.CurrentTemperature / 10) - 273.15, 1)
                $status = if ($tempC -lt 60) { 'PASS' } elseif ($tempC -lt 80) { 'WARN' } else { 'FAIL' }
                $sc = if ($tempC -lt 60) { 7 } elseif ($tempC -lt 80) { 4 } else { 0 }
                Add-Result -Category 'Thermal' -Item "Vung nhiet $i (idle)" -Status $status -Detail "$tempC C" -Score $sc -MaxScore 7
                $i++
            }
        } else {
            Add-Result -Category 'Thermal' -Item 'Doc nhiet do qua WMI' -Status 'INFO' -Detail "May nay khong ho tro doc nhiet do qua WMI (rat pho bien tren laptop OEM). KHUYEN NGHI: cai them HWiNFO64 (mien phi) de xem nhiet do CPU/GPU/SSD chinh xac, dac biet quan trong khi mua may cu." -Score 7 -MaxScore 7
        }
    } catch {
        Add-Result -Category 'Thermal' -Item 'Loi doc nhiet do' -Status 'INFO' -Detail "Khong doc duoc - khuyen nghi dung HWiNFO64" -Score 7 -MaxScore 7
    }
}
#endregion

#region ============== CHECK: DISPLAY ==============
function Check-Display {
    Write-Section "MAN HINH (DISPLAY)"
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue
        $screens = [System.Windows.Forms.Screen]::AllScreens
        $gpuInfo = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.CurrentHorizontalResolution -gt 0 }

        $i = 1
        foreach ($s in $screens) {
            Add-Result -Category 'Display' -Item "Man hinh $i ($($s.DeviceName))" -Status 'INFO' -Detail "Do phan giai: $($s.Bounds.Width) x $($s.Bounds.Height) - Primary: $($s.Primary)"
            $i++
        }
        foreach ($g in $gpuInfo) {
            Add-Result -Category 'Display' -Item "Tan so quet - $($g.Name)" -Status 'INFO' -Detail "$($g.CurrentRefreshRate) Hz"
        }
        Add-Result -Category 'Display' -Item 'So man hinh dang ket noi' -Status 'PASS' -Detail "$($screens.Count) man hinh" -Score 5 -MaxScore 5
    } catch {
        Add-Result -Category 'Display' -Item 'Loi doc Display' -Status 'WARN' -Detail $_.Exception.Message -Score 2 -MaxScore 5
    }
}
#endregion

#region ============== CHECK: AUDIO ==============
function Check-Audio {
    Write-Section "AM THANH (AUDIO DEVICES)"
    try {
        $sounds = Get-CimInstance Win32_SoundDevice -ErrorAction Stop
        if ($sounds) {
            foreach ($s in $sounds) {
                $st = if ("$($s.Status)" -eq 'OK') { 'PASS' } else { 'WARN' }
                Add-Result -Category 'Audio' -Item $s.Name -Status $st -Detail "Manufacturer: $($s.Manufacturer) - Status: $($s.Status)"
            }
            Add-Result -Category 'Audio' -Item 'Thiet bi am thanh' -Status 'PASS' -Detail "Phat hien $($sounds.Count) thiet bi" -Score 4 -MaxScore 4
        } else {
            Add-Result -Category 'Audio' -Item 'Thiet bi am thanh' -Status 'FAIL' -Detail "Khong phat hien thiet bi am thanh nao!" -Score 0 -MaxScore 4
        }
    } catch {
        Add-Result -Category 'Audio' -Item 'Loi doc Audio' -Status 'WARN' -Detail $_.Exception.Message -Score 2 -MaxScore 4
    }
}
#endregion

#region ============== CHECK: NETWORK ==============
function Check-Network {
    Write-Section "MANG (NETWORK)"
    try {
        $adapters = Get-NetAdapter -ErrorAction Stop | Where-Object { $_.Status -ne 'Disabled' }
        foreach ($a in $adapters) {
            Add-Result -Category 'Network' -Item "$($a.Name) ($($a.InterfaceDescription))" -Status 'INFO' -Detail "Status: $($a.Status) - Speed: $($a.LinkSpeed) - MAC: $($a.MacAddress)"
        }

        try {
            $wlanInfo = netsh wlan show interfaces 2>$null
            $signalLine = $wlanInfo | Select-String "Signal"
            if ($signalLine) {
                Add-Result -Category 'Network' -Item 'WiFi Signal' -Status 'INFO' -Detail ($signalLine.ToString().Trim())
            }
        } catch {}

        try {
            $pingResult = Test-Connection -ComputerName "8.8.8.8" -Count 2 -ErrorAction Stop
            $avgLatency = [math]::Round(($pingResult | Measure-Object -Property ResponseTime -Average).Average, 0)
            Add-Result -Category 'Network' -Item 'Ket noi Internet' -Status 'PASS' -Detail "Ping thanh cong - Latency trung binh: $avgLatency ms" -Score 6 -MaxScore 6
        } catch {
            Add-Result -Category 'Network' -Item 'Ket noi Internet' -Status 'WARN' -Detail "Khong ping duoc 8.8.8.8 - kiem tra lai ket noi mang" -Score 2 -MaxScore 6
        }

        try {
            $bt = Get-PnpDevice -Class Bluetooth -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'OK' }
            if ($bt) {
                Add-Result -Category 'Network' -Item 'Bluetooth' -Status 'PASS' -Detail "Phat hien $($bt.Count) thiet bi Bluetooth hoat dong"
            } else {
                Add-Result -Category 'Network' -Item 'Bluetooth' -Status 'INFO' -Detail "Khong phat hien Bluetooth dang hoat dong"
            }
        } catch {}
    } catch {
        Add-Result -Category 'Network' -Item 'Loi doc Network' -Status 'WARN' -Detail $_.Exception.Message -Score 2 -MaxScore 6
    }
}
#endregion

#region ============== CHECK: SECURITY ==============
function Check-Security {
    Write-Section "BAO MAT (SECURITY BASELINE)"

    try {
        $defender = Get-MpComputerStatus -ErrorAction SilentlyContinue
        if ($defender) {
            $st = if ($defender.RealTimeProtectionEnabled) { 'PASS' } else { 'WARN' }
            $sc = if ($defender.RealTimeProtectionEnabled) { 3 } else { 1 }
            Add-Result -Category 'Security' -Item 'Windows Defender' -Status $st -Detail "RealTimeProtection: $($defender.RealTimeProtectionEnabled) - AntivirusEnabled: $($defender.AntivirusEnabled)" -Score $sc -MaxScore 3
        } else {
            Add-Result -Category 'Security' -Item 'Windows Defender' -Status 'INFO' -Detail "Khong doc duoc (co the dang dung AV khac)" -Score 2 -MaxScore 3
        }
    } catch {
        Add-Result -Category 'Security' -Item 'Windows Defender' -Status 'INFO' -Detail "Khong doc duoc" -Score 2 -MaxScore 3
    }

    try {
        $tpm = Get-Tpm -ErrorAction SilentlyContinue
        if ($tpm) {
            $st = if ($tpm.TpmPresent -and $tpm.TpmReady) { 'PASS' } else { 'WARN' }
            Add-Result -Category 'Security' -Item 'TPM' -Status $st -Detail "Present: $($tpm.TpmPresent) - Ready: $($tpm.TpmReady) (can cho Windows 11)"
        }
    } catch {
        Add-Result -Category 'Security' -Item 'TPM' -Status 'INFO' -Detail "Khong doc duoc thong tin TPM"
    }

    try {
        $sb = Confirm-SecureBootUEFI -ErrorAction Stop
        Add-Result -Category 'Security' -Item 'Secure Boot' -Status 'INFO' -Detail "Enabled: $sb"
    } catch {
        Add-Result -Category 'Security' -Item 'Secure Boot' -Status 'INFO' -Detail "May dung Legacy BIOS hoac khong doc duoc trang thai Secure Boot"
    }

    try {
        $bl = Get-BitLockerVolume -ErrorAction SilentlyContinue | Where-Object { $_.MountPoint -eq $env:SystemDrive }
        if ($bl) {
            Add-Result -Category 'Security' -Item 'BitLocker (o he thong)' -Status 'INFO' -Detail "Trang thai: $($bl.ProtectionStatus) -- CANH BAO QUAN TRONG: neu mua may cu va o bi BitLocker khoa (ProtectionStatus = On) thi PHAI yeu cau nguoi ban cung cap Recovery Key, neu khong se khong the cai lai Windows hoac truy cap du lieu sau nay"
        }
    } catch {
        Add-Result -Category 'Security' -Item 'BitLocker' -Status 'INFO' -Detail "Khong doc duoc trang thai BitLocker"
    }

    try {
        $fw = Get-NetFirewallProfile -ErrorAction Stop
        $allEnabled = (($fw | Where-Object { -not $_.Enabled }).Count -eq 0)
        $st = if ($allEnabled) { 'PASS' } else { 'WARN' }
        $sc = if ($allEnabled) { 3 } else { 1 }
        Add-Result -Category 'Security' -Item 'Firewall' -Status $st -Detail "Tat ca profile enabled: $allEnabled" -Score $sc -MaxScore 3
    } catch {
        Add-Result -Category 'Security' -Item 'Firewall' -Status 'INFO' -Detail "Khong doc duoc" -Score 0 -MaxScore 3
    }
}
#endregion

#region ============== CHECK: STABILITY / CRASH HISTORY ==============
function Check-Stability {
    Write-Section "DO ON DINH (CRASH / LOI HE THONG 30 NGAY QUA)"
    try {
        $startDate = (Get-Date).AddDays(-30)
        $criticalErrors = Get-WinEvent -FilterHashtable @{LogName='System'; Level=1,2; StartTime=$startDate} -ErrorAction SilentlyContinue
        $errorCount = if ($criticalErrors) { $criticalErrors.Count } else { 0 }

        $bsodEvents = Get-WinEvent -FilterHashtable @{LogName='System'; Id=41; StartTime=$startDate} -ErrorAction SilentlyContinue
        $bsodCount = if ($bsodEvents) { $bsodEvents.Count } else { 0 }

        $st = if ($bsodCount -eq 0 -and $errorCount -lt 20) { 'PASS' } elseif ($bsodCount -le 2) { 'WARN' } else { 'FAIL' }
        $sc = if ($bsodCount -eq 0 -and $errorCount -lt 20) { 11 } elseif ($bsodCount -le 2) { 6 } else { 0 }

        Add-Result -Category 'Stability' -Item 'Lich su loi he thong (30 ngay)' -Status $st -Detail "Critical/Error events: $errorCount | Unexpected shutdown / Kernel-Power 41 (thuong la dau hieu BSOD hoac mat dien dot ngot): $bsodCount" -Score $sc -MaxScore 11

        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
        if ($os) {
            $installAge = (Get-Date) - $os.InstallDate
            Add-Result -Category 'Stability' -Item 'Tuoi ban cai Windows' -Status 'INFO' -Detail "Da cai duoc $([math]::Round($installAge.TotalDays,0)) ngay (luu y: cai lai Windows ngay truoc khi ban co the la dau hieu 'lam moi' may de che loi/du lieu cu)"
        }
    } catch {
        Add-Result -Category 'Stability' -Item 'Loi doc Event Log' -Status 'WARN' -Detail $_.Exception.Message -Score 5 -MaxScore 11
    }
}
#endregion

#region ============== CHECK: PERFORMANCE (WinSAT) - thong tin them ==============
function Check-Performance {
    Write-Section "CHI SO HIEU NANG THAM KHAO (WinSAT)"
    try {
        $winsat = Get-CimInstance Win32_WinSAT -ErrorAction SilentlyContinue
        if ($winsat -and $winsat.WinSATAssessmentState -eq 1) {
            Add-Result -Category 'Performance' -Item 'WinSAT Scores' -Status 'INFO' -Detail "CPU: $($winsat.CPUScore) | RAM: $($winsat.MemoryScore) | Disk: $($winsat.DiskScore) | Graphics: $($winsat.GraphicsScore) | D3D: $($winsat.D3DScore)"
        } else {
            Add-Result -Category 'Performance' -Item 'WinSAT Scores' -Status 'INFO' -Detail "Chua co du lieu WinSAT hop le (binh thuong tren Win10/11 hien dai). Co the chay thu cong: mo CMD admin va go 'winsat formal' (mat vai phut)"
        }
    } catch {
        Add-Result -Category 'Performance' -Item 'WinSAT' -Status 'INFO' -Detail "Khong doc duoc du lieu WinSAT"
    }
}
#endregion

#region ============== CHECK: PERIPHERALS / USB ==============
function Check-Peripherals {
    Write-Section "THIET BI NGOAI VI / USB / WEBCAM"
    try {
        $usbControllers = Get-CimInstance Win32_USBController -ErrorAction SilentlyContinue
        if ($usbControllers) {
            Add-Result -Category 'Peripherals' -Item 'USB Controllers' -Status 'INFO' -Detail "Phat hien $($usbControllers.Count) USB controller"
        }

        $usbDevices = Get-PnpDevice -Class USB -Status OK -ErrorAction SilentlyContinue
        if ($usbDevices) {
            $names = ($usbDevices.FriendlyName | Where-Object { $_ } | Select-Object -Unique) -join ', '
            Add-Result -Category 'Peripherals' -Item 'Thiet bi USB dang ket noi' -Status 'INFO' -Detail "$($usbDevices.Count) thiet bi: $names"
        }

        $cam = Get-PnpDevice -Class Camera -ErrorAction SilentlyContinue
        if (-not $cam) { $cam = Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match 'camera|webcam' } }
        if ($cam) {
            $okCount = ($cam | Where-Object { $_.Status -eq 'OK' }).Count
            $st = if ($okCount -gt 0) { 'PASS' } else { 'WARN' }
            Add-Result -Category 'Peripherals' -Item 'Webcam' -Status $st -Detail "Phat hien: $(($cam.FriendlyName | Select-Object -Unique) -join ', ')"
        } else {
            Add-Result -Category 'Peripherals' -Item 'Webcam' -Status 'INFO' -Detail "Khong phat hien webcam qua PnP"
        }
    } catch {
        Add-Result -Category 'Peripherals' -Item 'Loi doc Peripherals' -Status 'INFO' -Detail $_.Exception.Message
    }
}
#endregion

#region ============== MANUAL TEST: KEYBOARD ==============
function Test-Keyboard {
    Write-Section "TEST BAN PHIM (CAN BAN THAO TAC TAY)"
    $ans = Read-Host "  Chay cong cu test tung phim khong? (Y/N)"
    if ($ans -notmatch '^[Yy]') {
        Add-Result -Category 'Manual' -Item 'Test ban phim' -Status 'INFO' -Detail "Nguoi dung bo qua" -Score 0 -MaxScore 5
        return
    }

    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing

        $form = New-Object System.Windows.Forms.Form
        $form.Text = "Keyboard Tester - Nhan TAT CA cac phim, sau do dong cua so nay"
        $form.Size = New-Object System.Drawing.Size(700,500)
        $form.StartPosition = "CenterScreen"
        $form.TopMost = $true
        $form.KeyPreview = $true

        $label = New-Object System.Windows.Forms.Label
        $label.Text = "Da nhan: 0 phim khac nhau"
        $label.AutoSize = $true
        $label.Location = New-Object System.Drawing.Point(10,10)
        $label.Font = New-Object System.Drawing.Font("Segoe UI", 12, [System.Drawing.FontStyle]::Bold)
        $form.Controls.Add($label)

        $textBox = New-Object System.Windows.Forms.TextBox
        $textBox.Multiline = $true
        $textBox.ScrollBars = "Vertical"
        $textBox.Location = New-Object System.Drawing.Point(10,50)
        $textBox.Size = New-Object System.Drawing.Size(670,400)
        $textBox.ReadOnly = $true
        $form.Controls.Add($textBox)

        $pressedKeys = New-Object System.Collections.Generic.HashSet[string]

        $form.Add_KeyDown({
            param($s, $e)
            $null = $pressedKeys.Add($e.KeyCode.ToString())
            $label.Text = "Da nhan: $($pressedKeys.Count) phim khac nhau"
            $textBox.AppendText("$($e.KeyCode)  ")
            $e.SuppressKeyPress = $true
        })

        [void]$form.ShowDialog()

        $confirm = Read-Host "  Tat ca cac phim (chu, so, F1-F12, mui ten, phim dac biet) deu hoat dong binh thuong? (Y/N)"
        if ($confirm -match '^[Yy]') {
            Add-Result -Category 'Manual' -Item 'Test ban phim' -Status 'PASS' -Detail "Nguoi dung xac nhan: $($pressedKeys.Count) phim da test, hoat dong tot" -Score 5 -MaxScore 5
        } else {
            $detail = Read-Host "  Phim nao bi loi/liet? (ghi de luu vao bao cao)"
            Add-Result -Category 'Manual' -Item 'Test ban phim' -Status 'FAIL' -Detail "Phim loi theo nguoi dung bao cao: $detail" -Score 0 -MaxScore 5
        }
    } catch {
        Add-Result -Category 'Manual' -Item 'Test ban phim' -Status 'WARN' -Detail "Khong mo duoc cong cu test: $($_.Exception.Message)" -Score 0 -MaxScore 5
    }
}
#endregion

#region ============== MANUAL TEST: SCREEN ==============
function Test-Screen {
    Write-Section "TEST MAN HINH (DEAD PIXEL / SOC MAN HINH)"
    $ans = Read-Host "  Chay test man hinh full-screen (kiem tra dead pixel/soc/anh sang khong deu) khong? (Y/N)"
    if ($ans -notmatch '^[Yy]') {
        Add-Result -Category 'Manual' -Item 'Test man hinh' -Status 'INFO' -Detail "Nguoi dung bo qua" -Score 0 -MaxScore 5
        return
    }

    Write-Host "  Huong dan: nhan SPACE de doi mau, nhan ESC de thoat. Quan sat ky tung mau de tim diem chet/soc." -ForegroundColor Yellow
    Start-Sleep -Seconds 2

    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing

        $colors = @([System.Drawing.Color]::Red, [System.Drawing.Color]::Lime, [System.Drawing.Color]::Blue, [System.Drawing.Color]::White, [System.Drawing.Color]::Black, [System.Drawing.Color]::FromArgb(128,128,128))
        $script:idx = 0

        $form = New-Object System.Windows.Forms.Form
        $form.FormBorderStyle = 'None'
        $form.WindowState = 'Maximized'
        $form.TopMost = $true
        $form.BackColor = $colors[0]
        $form.KeyPreview = $true

        $hint = New-Object System.Windows.Forms.Label
        $hint.Text = "SPACE: doi mau | ESC: thoat"
        $hint.ForeColor = [System.Drawing.Color]::Gray
        $hint.AutoSize = $true
        $hint.Location = New-Object System.Drawing.Point(20,20)
        $form.Controls.Add($hint)

        $form.Add_KeyDown({
            param($s,$e)
            if ($e.KeyCode -eq 'Escape') {
                $form.Close()
            } elseif ($e.KeyCode -eq 'Space') {
                $script:idx = ($script:idx + 1) % $colors.Count
                $form.BackColor = $colors[$script:idx]
            }
        })

        [void]$form.ShowDialog()

        $confirm = Read-Host "  Man hinh co dead pixel, soc, hoac anh sang khong deu khong? (Y/N)"
        if ($confirm -match '^[Yy]') {
            $detail = Read-Host "  Mo ta vi tri/loi quan sat duoc"
            Add-Result -Category 'Manual' -Item 'Test man hinh' -Status 'FAIL' -Detail "Phat hien loi: $detail" -Score 0 -MaxScore 5
        } else {
            Add-Result -Category 'Manual' -Item 'Test man hinh' -Status 'PASS' -Detail "Khong phat hien dead pixel/soc man hinh" -Score 5 -MaxScore 5
        }
    } catch {
        Add-Result -Category 'Manual' -Item 'Test man hinh' -Status 'WARN' -Detail "Khong mo duoc cong cu test: $($_.Exception.Message)" -Score 0 -MaxScore 5
    }
}
#endregion

#region ============== MANUAL TEST: SPEAKER / MIC / WEBCAM ==============
function Test-AudioVisualPeripherals {
    Write-Section "TEST LOA / MIC / WEBCAM (CAN BAN THAO TAC TAY)"

    $ans = Read-Host "  Test loa: phat am thanh thu? (Y/N)"
    if ($ans -match '^[Yy]') {
        try {
            $wav = Join-Path $env:WINDIR "Media\Windows Notify Calendar.wav"
            if (Test-Path $wav) {
                (New-Object Media.SoundPlayer $wav).PlaySync()
            } else {
                [console]::beep(800,300); [console]::beep(1000,300)
            }
        } catch {
            try { [console]::beep(800,300); [console]::beep(1000,300) } catch {}
        }
        $heard = Read-Host "  Ban co nghe ro am thanh tu loa khong? (Y/N)"
        if ($heard -match '^[Yy]') {
            Add-Result -Category 'Manual' -Item 'Test loa' -Status 'PASS' -Detail "Nguoi dung xac nhan nghe ro" -Score 2 -MaxScore 2
        } else {
            Add-Result -Category 'Manual' -Item 'Test loa' -Status 'FAIL' -Detail "Nguoi dung khong nghe thay/nghe khong ro" -Score 0 -MaxScore 2
        }
    } else {
        Add-Result -Category 'Manual' -Item 'Test loa' -Status 'INFO' -Detail "Bo qua" -Score 0 -MaxScore 2
    }

    $ans2 = Read-Host "  Test Mic: mo Settings > Sound de xem muc tin hieu micro khi noi? (Y/N)"
    if ($ans2 -match '^[Yy]') {
        try { Start-Process "ms-settings:sound" } catch {}
        Read-Host "  Noi thu vai cau va quan sat thanh muc tin hieu mic trong Settings, xong thi Enter de tiep tuc"
        $micOk = Read-Host "  Mic co nhan tin hieu (thanh muc di chuyen khi noi) khong? (Y/N)"
        if ($micOk -match '^[Yy]') {
            Add-Result -Category 'Manual' -Item 'Test Microphone' -Status 'PASS' -Detail "Nguoi dung xac nhan mic hoat dong" -Score 2 -MaxScore 2
        } else {
            Add-Result -Category 'Manual' -Item 'Test Microphone' -Status 'FAIL' -Detail "Mic khong nhan tin hieu" -Score 0 -MaxScore 2
        }
    } else {
        Add-Result -Category 'Manual' -Item 'Test Microphone' -Status 'INFO' -Detail "Bo qua" -Score 0 -MaxScore 2
    }

    $ans3 = Read-Host "  Test Webcam: mo app Camera de kiem tra? (Y/N)"
    if ($ans3 -match '^[Yy]') {
        try {
            Start-Process "microsoft.windows.camera:" -ErrorAction Stop
            Read-Host "  Kiem tra hinh anh webcam co ro, khong bi soc/den. Xong thi Enter de tiep tuc"
            $camOk = Read-Host "  Webcam hoat dong tot khong? (Y/N)"
            if ($camOk -match '^[Yy]') {
                Add-Result -Category 'Manual' -Item 'Test Webcam' -Status 'PASS' -Detail "Nguoi dung xac nhan webcam hoat dong tot" -Score 1 -MaxScore 1
            } else {
                Add-Result -Category 'Manual' -Item 'Test Webcam' -Status 'FAIL' -Detail "Webcam co van de" -Score 0 -MaxScore 1
            }
        } catch {
            Add-Result -Category 'Manual' -Item 'Test Webcam' -Status 'INFO' -Detail "Khong mo duoc app Camera (co the may khong co webcam hoac app bi go bo)" -Score 0 -MaxScore 1
        }
    } else {
        Add-Result -Category 'Manual' -Item 'Test Webcam' -Status 'INFO' -Detail "Bo qua" -Score 0 -MaxScore 1
    }
}
#endregion

#region ============== REPORT GENERATION (HTML) ==============
function New-HtmlReport {
    param([string]$OutputPath)

    $scored = $Global:Results | Where-Object { $_.MaxScore -gt 0 }
    $totalScore = ($scored | Measure-Object -Property Score -Sum).Sum
    $totalMax   = ($scored | Measure-Object -Property MaxScore -Sum).Sum
    if (-not $totalScore) { $totalScore = 0 }
    if (-not $totalMax) { $totalMax = 0 }
    $percent = if ($totalMax -gt 0) { [math]::Round(($totalScore / $totalMax) * 100, 1) } else { 0 }

    $grade = if ($percent -ge 90) { 'A - Xuat sac' }
             elseif ($percent -ge 75) { 'B - Tot' }
             elseif ($percent -ge 60) { 'C - Trung binh, can luu y' }
             elseif ($percent -ge 40) { 'D - Yeu, nen can nhac ky' }
             else { 'F - Kem, can dam phan gia rat sau hoac xem xet lai' }

    $gradeColor = if ($percent -ge 90) { '#22c55e' } elseif ($percent -ge 75) { '#84cc16' } elseif ($percent -ge 60) { '#eab308' } elseif ($percent -ge 40) { '#f97316' } else { '#ef4444' }

    $failCount = ($Global:Results | Where-Object { $_.Status -eq 'FAIL' }).Count
    $warnCount = ($Global:Results | Where-Object { $_.Status -eq 'WARN' }).Count

    $sb = New-Object System.Text.StringBuilder

    $header = @"
<!DOCTYPE html>
<html lang="vi">
<head>
<meta charset="UTF-8">
<title>Bao cao Kiem tra Suc khoe PC/Laptop</title>
<style>
  body { font-family: 'Segoe UI', Arial, sans-serif; background:#0f172a; color:#e2e8f0; margin:0; padding:30px; }
  .container { max-width: 1000px; margin: 0 auto; }
  h1 { color:#f8fafc; }
  .summary { background:#1e293b; border-radius:12px; padding:24px; margin-bottom:24px; display:flex; align-items:center; gap:30px; flex-wrap:wrap; }
  .score-circle { font-size:48px; font-weight:bold; color:$gradeColor; }
  .grade-text { font-size:20px; font-weight:600; color:$gradeColor; }
  .stat-box { background:#334155; padding:10px 16px; border-radius:8px; }
  .category { background:#1e293b; border-radius:10px; margin-bottom:16px; overflow:hidden; }
  .category-header { background:#334155; padding:12px 18px; font-weight:600; font-size:16px; }
  table { width:100%; border-collapse:collapse; }
  td { padding:10px 18px; border-top:1px solid #334155; vertical-align:top; }
  .item-name { width:25%; font-weight:600; color:#cbd5e1; }
  .detail { color:#94a3b8; }
  .badge { display:inline-block; padding:3px 10px; border-radius:6px; font-size:12px; font-weight:700; margin-right:6px; }
  .PASS { background:#16a34a33; color:#4ade80; }
  .WARN { background:#ca8a0433; color:#facc15; }
  .FAIL { background:#dc262633; color:#f87171; }
  .INFO { background:#0ea5e933; color:#38bdf8; }
  .footer { color:#64748b; margin-top:30px; font-size:13px; line-height:1.6; }
</style>
</head>
<body>
<div class="container">
<h1>Bao cao Kiem tra Suc khoe PC/Laptop</h1>
<p style="color:#94a3b8;">Thoi gian quet: $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')</p>

<div class="summary">
  <div>
    <div class="score-circle">$percent%</div>
    <div class="grade-text">$grade</div>
  </div>
  <div class="stat-box">Loi nghiem trong: $failCount</div>
  <div class="stat-box">Canh bao: $warnCount</div>
  <div class="stat-box">Diem: $totalScore / $totalMax</div>
</div>
"@
    [void]$sb.Append($header)

    $categories = $Global:Results | Select-Object -ExpandProperty Category -Unique
    foreach ($cat in $categories) {
        [void]$sb.Append("<div class='category'><div class='category-header'>$(Esc $cat)</div><table>")
        $items = $Global:Results | Where-Object { $_.Category -eq $cat }
        foreach ($item in $items) {
            $scoreText = if ($item.MaxScore -gt 0) { " <span style='color:#64748b'>($($item.Score)/$($item.MaxScore) diem)</span>" } else { "" }
            [void]$sb.Append("<tr><td class='item-name'>$(Esc $item.Item)</td><td><span class='badge $($item.Status)'>$($item.Status)</span><span class='detail'>$(Esc $item.Detail)</span>$scoreText</td></tr>")
        }
        [void]$sb.Append("</table></div>")
    }

    $footer = @"
<div class="footer">
  <p><b>Bao cao nay duoc tao tu dong, mang tinh tham khao.</b> Khuyen nghi ket hop kiem tra truc tiep truoc khi quyet dinh mua:</p>
  <ul>
    <li>Doi chieu Serial Number / Model trong bao cao nay voi tem duoi day may va voi listing cua nguoi ban</li>
    <li>Kiem tra vo may xem co dau hieu da mo/sua chua (oc trang, keo dan lech) khong</li>
    <li>Neu BitLocker dang khoa o he thong, PHAI lay Recovery Key tu nguoi ban truoc khi thanh toan</li>
    <li>Hoi nguoi ban hoa don mua hang / phieu bao hanh con han (neu co) de kiem tra ngay xuat xu</li>
    <li>Nhiet do doc qua WMI co the khong day du - nen dung them HWiNFO64 de kiem tra ky truoc khi quyet dinh cuoi cung</li>
  </ul>
</div>
</div>
</body>
</html>
"@
    [void]$sb.Append($footer)

    $sb.ToString() | Out-File -FilePath $OutputPath -Encoding UTF8
}
#endregion

#region ============== MAIN EXECUTION ==============
Clear-Host
Write-Host @"
===============================================================
   PC / LAPTOP HEALTH CHECK - ALL IN ONE  (v1.0)
   Cong cu kiem tra toan dien truoc khi mua may cu
===============================================================
"@ -ForegroundColor Magenta

Write-Host "Dang chay voi quyen Administrator. Bat dau quet toan bo he thong...`n" -ForegroundColor Green

$autoChecks = @(
    'Check-SystemInfo','Check-OS','Check-CPU','Check-RAM','Check-Storage',
    'Check-GPU','Check-Battery','Check-Temperature','Check-Display','Check-Audio',
    'Check-Network','Check-Security','Check-Stability','Check-Performance','Check-Peripherals'
)
foreach ($fnName in $autoChecks) {
    try {
        & $fnName
    } catch {
        Write-Host "  [LOI] Khong chay duoc $fnName : $($_.Exception.Message)" -ForegroundColor Red
    }
}

Write-Section "STRESS TEST CPU (TUY CHON)"
$stressAns = Read-Host "  Chay stress test CPU 15s de kiem tra throttling/qua nhiet? Quat se chay to tam thoi. (Y/N)"
if ($stressAns -match '^[Yy]') {
    try { Test-CPUStress -DurationSeconds 15 } catch { Write-Host "  Loi stress test: $($_.Exception.Message)" -ForegroundColor Red }
}

Write-Host ""
Write-Host "===============================================================" -ForegroundColor DarkYellow
Write-Host " PHAN TIEP THEO: CAC BAI TEST CAN BAN THAO TAC TAY" -ForegroundColor Yellow
Write-Host "===============================================================" -ForegroundColor DarkYellow
try { Test-Keyboard } catch { Write-Host "  Loi test ban phim: $($_.Exception.Message)" -ForegroundColor Red }
try { Test-Screen } catch { Write-Host "  Loi test man hinh: $($_.Exception.Message)" -ForegroundColor Red }
try { Test-AudioVisualPeripherals } catch { Write-Host "  Loi test loa/mic/webcam: $($_.Exception.Message)" -ForegroundColor Red }

Write-Section "TONG KET"
$scored = $Global:Results | Where-Object { $_.MaxScore -gt 0 }
$totalScore = ($scored | Measure-Object -Property Score -Sum).Sum
$totalMax   = ($scored | Measure-Object -Property MaxScore -Sum).Sum
if (-not $totalScore) { $totalScore = 0 }
if (-not $totalMax) { $totalMax = 0 }
$percent = if ($totalMax -gt 0) { [math]::Round(($totalScore / $totalMax) * 100, 1) } else { 0 }
$elapsed = (Get-Date) - $Global:ScanStartTime

Write-Host ""
Write-Host ("  DIEM TONG: {0} / {1}  =>  {2}%" -f $totalScore, $totalMax, $percent) -ForegroundColor White -BackgroundColor DarkBlue
Write-Host ("  Thoi gian quet: {0} phut {1} giay" -f [int]$elapsed.TotalMinutes, $elapsed.Seconds) -ForegroundColor Gray
Write-Host ""

$reportFile = Join-Path $env:USERPROFILE "Desktop\PC_Health_Report_$(Get-Date -Format 'yyyyMMdd_HHmmss').html"
try {
    New-HtmlReport -OutputPath $reportFile
    Write-Host "  Bao cao chi tiet da duoc luu tai:" -ForegroundColor Green
    Write-Host "  $reportFile" -ForegroundColor Green
    Start-Process $reportFile
} catch {
    Write-Host "  Khong tao duoc file bao cao HTML: $($_.Exception.Message)" -ForegroundColor Red
}

Write-Host ""
Write-Host "Hoan tat! Nhan Enter de dong cua so nay." -ForegroundColor Cyan
Read-Host
#endregion
