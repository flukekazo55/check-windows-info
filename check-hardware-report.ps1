<#
check-hardware-report.ps1 (v3 - FINAL)
- Responsive layout (mobile 1 col / desktop 2 cols)
- Row-card detail list (no tables)
- Tooltip on hover (Tippy.js)
- Collapsible cards (m-card collapse/expand)
Author: flukekazo55

Build EXE (PS2EXE):
Install-Module ps2exe -Scope CurrentUser -Force
Invoke-PS2EXE -InputFile ".\check-hardware-report.ps1" -OutputFile ".\check-hardware-report.exe" -RequireAdmin -NoConsole -NoConfigFile -x64
#>

param(
  [int]$MaxDrivers = 500,
  [int]$MaxUpdates = 300
)

# ===================== Host / Silent Mode =====================
$IsConsoleHost = ($Host.Name -eq 'ConsoleHost')
$Silent = -not $IsConsoleHost

# ===================== Output Folder (fixed, overwrite) =====================
function New-OutputDir {
  $dir = Join-Path ([Environment]::GetFolderPath('Desktop')) "CheckHardwareReport"
  New-Item -ItemType Directory -Path $dir -Force | Out-Null
  return $dir
}
$outDir = New-OutputDir

$logPath = Join-Path $outDir 'RunLog.txt'
try { if (Test-Path $logPath) { Remove-Item $logPath -Force -ErrorAction SilentlyContinue } } catch {}

function Write-Log {
  param(
    [Parameter(Mandatory=$true)][string]$Message,
    [ValidateSet('INFO','WARN','ERROR')][string]$Level = 'INFO'
  )
  $line = "[{0}] [{1}] {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
  try { Add-Content -Path $logPath -Value $line -Encoding UTF8 } catch {}
}

function Write-Ui {
  param([string]$Message, [ConsoleColor]$Color = [ConsoleColor]::White)
  if (-not $Silent) { Write-Host $Message -ForegroundColor $Color }
  Write-Log -Message $Message -Level 'INFO'
}

# ===================== Admin =====================
function Test-IsAdmin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  $p  = New-Object Security.Principal.WindowsPrincipal($id)
  return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Ensure-Admin {
  if (-not (Test-IsAdmin)) {
    Write-Log -Level 'WARN' -Message 'Re-launching as Administrator...'
    $argsList = @('-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$PSCommandPath`"",' -MaxDrivers', $MaxDrivers, '-MaxUpdates', $MaxUpdates)
    Start-Process powershell.exe -Verb RunAs -ArgumentList $argsList | Out-Null
    exit
  }
}

# ===================== Helpers =====================
function HtmlEscape {
  param([string]$s)
  if ($null -eq $s) { return '' }
  [System.Net.WebUtility]::HtmlEncode($s)
}
function HtmlAttrEscape {
  param([string]$s)
  if ($null -eq $s) { return '' }
  [System.Net.WebUtility]::HtmlEncode($s)
}
function Safe-GetCim {
  param([string]$Class, [string]$Namespace = 'root/cimv2', [string]$Filter = $null)
  try {
    if ($Filter) { Get-CimInstance -Namespace $Namespace -ClassName $Class -Filter $Filter -ErrorAction Stop }
    else { Get-CimInstance -Namespace $Namespace -ClassName $Class -ErrorAction Stop }
  } catch {
    Write-Log -Level 'WARN' -Message ("CIM failed: {0} ({1})" -f $Class, $_.Exception.Message)
    @()
  }
}
function BytesToGB {
  param($bytes)
  if ($null -eq $bytes) { return $null }
  [math]::Round(($bytes / 1GB), 2)
}
function NormalizeDate {
  param($d)
  try { (Get-Date $d).ToString('yyyy-MM-dd') } catch { '' }
}

# Row-card list builder (replaces tables)
function To-RowCardsHtml {
  param(
    [string]$title,
    $items,
    [scriptblock]$map,     # map item -> @{ Avatar='H'; Title=''; Sub=''; Chips=@('a','b') }
    [string]$emptyText = 'ไม่มีข้อมูล'
  )

  if ($null -eq $items -or ($items | Measure-Object).Count -eq 0) {
    return "<div class='mini-muted'>$(HtmlEscape $emptyText)</div>"
  }

  $cards = foreach ($it in @($items)) {
    $m = & $map $it

    $avatar = HtmlEscape ([string]$m.Avatar)

    $tText = [string]$m.Title
    $sText = [string]$m.Sub

    $tView = HtmlEscape $tText
    $sView = HtmlEscape $sText

    $tTip  = HtmlAttrEscape $tText
    $sTip  = HtmlAttrEscape $sText

    $chipsHtml = ""
    if ($m.Chips -and $m.Chips.Count -gt 0) {
      $chipsHtml = ($m.Chips | ForEach-Object { "<span class='chip'>$(HtmlEscape $_)</span>" }) -join ""
      $chipsHtml = "<div class='row-right'>$chipsHtml</div>"
    } else {
      $chipsHtml = "<div class='row-right'></div>"
    }

@"
<div class='row-card'>
  <div class='row-avatar'>$avatar</div>
  <div class='row-lines'>
    <div class='row-title'><span class='has-tip' data-tippy-content="$tTip">$tView</span></div>
    <div class='row-sub'><span class='has-tip' data-tippy-content="$sTip">$sView</span></div>
  </div>
  $chipsHtml
</div>
"@
  }

  return "<div class='list-title'>$(HtmlEscape $title)</div><div class='list'>$($cards -join "`n")</div>"
}

# ===================== Data Collection =====================
function Get-WindowsInfo {
  $os = Safe-GetCim 'Win32_OperatingSystem'
  $cs = Safe-GetCim 'Win32_ComputerSystem'
  $b  = Safe-GetCim 'Win32_BIOS'

  $win = [PSCustomObject]@{
    ComputerName     = $env:COMPUTERNAME
    Manufacturer     = ($cs | Select-Object -First 1).Manufacturer
    Model            = ($cs | Select-Object -First 1).Model
    WindowsCaption   = ($os | Select-Object -First 1).Caption
    Version          = ($os | Select-Object -First 1).Version
    BuildNumber      = ($os | Select-Object -First 1).BuildNumber
    OSArchitecture   = ($os | Select-Object -First 1).OSArchitecture
    InstallDate      = (NormalizeDate (($os | Select-Object -First 1).InstallDate))
    LastBootUpTime   = ($os | Select-Object -First 1).LastBootUpTime
    BIOSVersion      = (($b | Select-Object -First 1).SMBIOSBIOSVersion)
    BIOSReleaseDate  = (NormalizeDate (($b | Select-Object -First 1).ReleaseDate))
  }
  return $win
}

function Get-WindowsUpdates {
  try {
    $hf = Get-HotFix -ErrorAction Stop |
      Sort-Object InstalledOn -Descending |
      Select-Object -First $MaxUpdates HotFixID, Description, InstalledBy, InstalledOn
    return $hf
  } catch {
    Write-Log -Level 'WARN' -Message ("Get-HotFix failed: {0}" -f $_.Exception.Message)
    @()
  }
}

function Get-HardwareInventory {
  $cpu   = Safe-GetCim 'Win32_Processor' | Select-Object -First 1 Name, Manufacturer, NumberOfCores, NumberOfLogicalProcessors, MaxClockSpeed
  $ram   = Safe-GetCim 'Win32_PhysicalMemory' | Select-Object Manufacturer, PartNumber, Speed, Capacity, ConfiguredClockSpeed
  $gpu   = Safe-GetCim 'Win32_VideoController' | Select-Object Name, DriverVersion, VideoProcessor, AdapterRAM
  $disk  = Safe-GetCim 'Win32_DiskDrive' | Select-Object Model, InterfaceType, MediaType, Size, SerialNumber
  $board = Safe-GetCim 'Win32_BaseBoard' | Select-Object Manufacturer, Product, SerialNumber, Version
  $net   = Safe-GetCim 'Win32_NetworkAdapter' | Where-Object { $_.PhysicalAdapter -eq $true -and $_.NetEnabled -in $true,$false } |
           Select-Object Name, Manufacturer, MACAddress, NetEnabled, Speed

  $totalRam = $null
  try {
    $cs = Safe-GetCim 'Win32_ComputerSystem' | Select-Object -First 1 TotalPhysicalMemory
    $totalRam = BytesToGB $cs.TotalPhysicalMemory
  } catch {}

  return [PSCustomObject]@{
    CPU         = $cpu
    RAMTotalGB  = $totalRam
    RAMModules  = $ram
    GPU         = $gpu
    DiskDrives  = $disk
    Motherboard = $board
    Network     = ($net | Select-Object -First 30)
  }
}

function Get-DriversInstalled {
  try {
    $drv = Get-CimInstance Win32_PnPSignedDriver -ErrorAction Stop |
      Select-Object DeviceName, DeviceClass, DriverProviderName, DriverVersion, DriverDate, InfName, Manufacturer

    $drv = $drv |
      Sort-Object DeviceClass, DeviceName |
      Select-Object -First $MaxDrivers `
        DeviceClass, DeviceName, DriverProviderName, DriverVersion, DriverDate, InfName, Manufacturer

    return $drv
  } catch {
    Write-Log -Level 'WARN' -Message ("Drivers query failed: {0}" -f $_.Exception.Message)
    @()
  }
}

# ===================== UI Building =====================
function StatusDot {
  param([ValidateSet('good','warn','bad')] [string]$level)
  if ($level -eq 'good') { return "<span class='dot dot-good'></span>" }
  if ($level -eq 'warn') { return "<span class='dot dot-warn'></span>" }
  return "<span class='dot dot-bad'></span>"
}

function Card {
  param(
    [string]$id,
    [string]$title,
    [string]$subtitle,
    [ValidateSet('theme-green','theme-blue','theme-yellow','theme-purple')] [string]$theme,
    [string]$iconHtml,
    [string]$contentHtml,
    [bool]$collapsed = $false
  )
  $sub = ""
  if ($subtitle) { $sub = "<div class='card-sub'>$(HtmlEscape $subtitle)</div>" }

  $collapsedAttr = $(if($collapsed){"true"}else{"false"})

  return @"
<div class='m-card $theme' data-card-id='$(HtmlAttrEscape $id)' data-collapsed='$collapsedAttr'>
  <div class='m-head' role='button' tabindex='0' aria-expanded='$(if($collapsed){'false'}else{'true'})'>
    <div class='m-left'>
      <div class='m-icon'>$iconHtml</div>
      <div class='m-txt'>
        <div class='m-title'>$(HtmlEscape $title)</div>
        $sub
      </div>
    </div>
    <button type='button' class='m-toggle' aria-label='Toggle details'>
      <span class='m-toggle-text'>$(if($collapsed){'Show'}else{'Hide'})</span>
      <iconify-icon class='m-toggle-ico' icon='mdi:chevron-down' width='22' height='22'></iconify-icon>
    </button>
  </div>
  <div class='m-body'>
    $contentHtml
  </div>
</div>
"@
}

# ===================== Main =====================
try {
  Ensure-Admin
  Write-Ui "Collecting hardware & windows info..." Cyan

  $winInfo  = Get-WindowsInfo
  $updates  = Get-WindowsUpdates
  $hw       = Get-HardwareInventory
  $drivers  = Get-DriversInstalled

  # heuristic = rule-of-thumb (การประเมินแบบคร่าวๆตามหลักเกณฑ์)
  $levelUpdates = 'good'
  if (($updates | Measure-Object).Count -eq 0) { $levelUpdates = 'warn' }

  $levelDrivers = 'good'
  if (($drivers | Measure-Object).Count -eq 0) { $levelDrivers = 'warn' }

  $report = [PSCustomObject]@{
    GeneratedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    Author      = 'flukekazo55'
    Windows     = $winInfo
    Hardware    = $hw
    Updates     = ($updates | Select-Object -First $MaxUpdates)
    Drivers     = ($drivers | Select-Object -First $MaxDrivers)
    NotesTH     = @(
      "Driver ในรายงานนี้คือเวอร์ชันที่ติดตั้งอยู่ (installed) ไม่ใช่เวอร์ชันใหม่สุดบนเว็บ (latest).",
      "ถ้าต้องการเช็คว่าใหม่สุดหรือไม่ ให้เทียบกับเว็บผู้ผลิต (NVIDIA/AMD/Intel, ผู้ผลิตเมนบอร์ด, ผู้ผลิต SSD).",
      "UI v3: รายละเอียดใช้ row-card list + tooltip + collapse"
    )
  }

  # Write JSON
  $jsonPath = Join-Path $outDir 'Report.json'
  try { $report | ConvertTo-Json -Depth 8 | Out-File -FilePath $jsonPath -Encoding UTF8 } catch {}

  # HTML theme
  $bootstrap = 'https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css'

  $themeCss = @"
:root{
  /* ColorHunt palette */
  --p1:#F4EEFF; /* bg */
  --p2:#DCD6F7; /* surface */
  --p3:#A6B1E1; /* accent */
  --p4:#424874; /* primary text / deep */

  --bg1: var(--p1);
  --bg2: var(--p2);
  --text: var(--p4);
  --muted: rgba(66,72,116,.70);

  --shadow: 0 24px 60px rgba(66,72,116,.18);
  --shadow2: 0 16px 36px rgba(66,72,116,.14);

  --radius: 30px;
  --radiusSm: 18px;

  --good:#22c55e;
  --warn:#f59e0b;
  --bad:#ef4444;
}

html,body{
  font-family:'Kanit', system-ui, -apple-system, 'Segoe UI', Roboto, Arial, sans-serif;
  color: var(--text);
  background:
    radial-gradient(900px 520px at 12% 10%, rgba(166,177,225,.45), transparent 62%),
    radial-gradient(900px 520px at 90% 16%, rgba(220,214,247,.70), transparent 62%),
    linear-gradient(180deg, var(--bg1), var(--bg2));
}

/* responsive container */
.container{
  width: min(1120px, calc(100% - 28px));
  max-width: 1120px;
}

.hero{
  background: rgba(255,255,255,.62);
  border: 1px solid rgba(255,255,255,.78);
  border-radius: calc(var(--radius) + 10px);
  box-shadow: var(--shadow);
  padding: 16px 16px 14px 16px;
  backdrop-filter: blur(10px);
}
.hero h1{ font-weight: 900; letter-spacing:.2px; margin:0; }
.hero .meta{ color: var(--muted); margin-top: 6px; font-size: .95rem; }

/* grid */
.grid{
  display:grid;
  grid-template-columns: 1fr;
  gap: 14px;
  margin-top: 14px;
}
@media (min-width: 992px){
  .grid{ grid-template-columns: repeat(2, minmax(0,1fr)); }
}

/* cards */
.m-card{
  border-radius: var(--radius);
  box-shadow: var(--shadow2);
  border: 1px solid rgba(255,255,255,.78);
  overflow:hidden;
  background: rgba(255,255,255,.72);
  backdrop-filter: blur(10px);
}

.m-head{
  display:flex;
  align-items:center;
  justify-content:space-between;
  gap: 12px;
  padding: 14px 14px 10px 14px;
  user-select: none;
  cursor: pointer;
  outline: none;
}
.m-head:focus{ box-shadow: 0 0 0 3px rgba(99,179,237,.25); border-radius: 18px; }

.m-left{ display:flex; gap: 12px; align-items:center; min-width:0; }
.m-icon{
  width: 54px; height: 54px;
  border-radius: 20px;
  display:flex; align-items:center; justify-content:center;
  background: rgba(255,255,255,.92);
  border: 1px solid rgba(255,255,255,.78);
  box-shadow: 0 12px 22px rgba(16,24,40,.10);
  flex: 0 0 auto;
}
/* iconify */
.m-icon .ico{ display:block; color: rgba(18,24,38,.88); }

.m-title{
  font-weight: 900;
  letter-spacing: .2px;
  line-height: 1.1;
  white-space: nowrap;
  overflow:hidden;
  text-overflow: ellipsis;
}
.card-sub{
  margin-top: 4px;
  color: var(--muted);
  font-size: .92rem;
}

/* toggle button (right) */
.m-toggle{
  border: 1px solid rgba(255,255,255,.75);
  background: rgba(255,255,255,.55);
  border-radius: 999px;
  padding: 6px 10px;
  display:inline-flex;
  align-items:center;
  gap: 6px;
  color: rgba(27,36,48,.62);
  font-weight: 900;
}
.m-toggle:active{ transform: translateY(1px); }
.m-toggle-text{ font-size: .90rem; }
.m-toggle-ico{
  opacity: .8;
  transition: transform .2s ease;
}

/* body with smooth collapse */
.m-body{
  padding: 0 14px 14px 14px;
  overflow: hidden;
  max-height: 4000px;
  opacity: 1;
  transition: max-height .25s ease, opacity .20s ease, padding .20s ease;
}
.m-card.is-collapsed .m-body{
  max-height: 0px;
  opacity: 0;
  padding: 0 14px 0 14px;
}
.m-card.is-collapsed .m-toggle-ico{
  transform: rotate(-90deg);
}

/* mini text */
.mini-title{ font-weight: 900; margin: 12px 0 8px 0; }
.mini-muted{ color: var(--muted); padding: 8px 0; line-height: 1.35; }

.dot{ display:inline-block; width:10px; height:10px; border-radius: 999px; margin-right: 8px; }
.dot-good{ background: rgba(34,197,94,.95); }
.dot-warn{ background: rgba(245,158,11,.95); }
.dot-bad{ background: rgba(239,68,68,.95); }

.theme-blue{   background: linear-gradient(135deg, rgba(166,177,225,.40), rgba(244,238,255,.70)); }
.theme-green{  background: linear-gradient(135deg, rgba(220,214,247,.55), rgba(244,238,255,.75)); }
.theme-purple{ background: linear-gradient(135deg, rgba(166,177,225,.34), rgba(220,214,247,.72)); }
.theme-yellow{ background: linear-gradient(135deg, rgba(166,177,225,.28), rgba(244,238,255,.78)); }

/* ===== list cards (like your example) ===== */
.list-title{
  font-weight: 900;
  margin: 14px 0 10px 0;
}
.list{
  display:flex;
  flex-direction:column;
  gap: 10px;
}
.row-card{
  display:flex;
  align-items:center;
  gap: 12px;
  padding: 12px 12px;
  border-radius: 22px;
  background: rgba(255,255,255,.82);
  border: 1px solid rgba(255,255,255,.78);
  box-shadow: 0 10px 20px rgba(16,24,40,.08);
  overflow:hidden;
}
.row-avatar{
  width: 42px; height: 42px;
  border-radius: 999px;
  flex: 0 0 auto;

  display:flex; align-items:center; justify-content:center;
  font-weight: 900;
  
  background: rgba(166,177,225,.55);
  border: 2px solid rgba(66,72,116,.12);
  color: rgba(66,72,116,.82);
}
.row-lines{ min-width:0; flex: 1 1 auto; }
.row-title{
  font-weight: 900;
  line-height: 1.2;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.row-sub{
  margin-top: 2px;
  color: var(--muted);
  font-size: .92rem;
  line-height: 1.25;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
.row-right{
  flex: 0 0 auto;
  display:flex;
  gap: 6px;
  flex-wrap: wrap;
  justify-content:flex-end;
  max-width: 44%;
}
.chip{
  display:inline-flex;
  align-items:center;
  padding: 6px 10px;
  border-radius: 999px;
  font-weight: 800;
  font-size: .82rem;

  background: rgba(220,214,247,.75);
  border: 1px solid rgba(66,72,116,.12);
  color: rgba(66,72,116,.90);
}
@media (max-width: 576px){
  .row-card{ align-items:flex-start; }
  .row-right{ max-width: 100%; padding-top: 8px; }
  .row-sub{ white-space: normal; }
}

/* tooltip trigger */
.has-tip{ cursor: help; }
.has-tip:hover{
  text-decoration: underline;
  text-decoration-style: dotted;
  text-underline-offset: 3px;
}

.footer{ color: var(--muted); margin-top: 12px; font-size: .95rem; padding-bottom: 8px; }
.badge-soft{
  display:inline-flex; align-items:center; gap:8px;
  padding: 7px 12px; border-radius: 999px;
  background: rgba(255,255,255,.65);
  border: 1px solid rgba(255,255,255,.80);
  font-weight: 800;
}

.btn-outline-primary{
  --bs-btn-color: var(--p4);
  --bs-btn-border-color: rgba(66,72,116,.35);
  --bs-btn-hover-bg: rgba(166,177,225,.35);
  --bs-btn-hover-border-color: rgba(66,72,116,.35);
  --bs-btn-hover-color: var(--p4);
}
.btn-outline-secondary{
  --bs-btn-color: rgba(66,72,116,.80);
  --bs-btn-border-color: rgba(66,72,116,.22);
  --bs-btn-hover-bg: rgba(220,214,247,.55);
  --bs-btn-hover-border-color: rgba(66,72,116,.22);
  --bs-btn-hover-color: var(--p4);
}
"@

  # ===== Build data -> row-cards =====
  $winItems = @(
    @{ A='PC'; T='Computer'; S=$winInfo.ComputerName; C=@() }
    @{ A='M';  T='Manufacturer / Model'; S=("{0} / {1}" -f $winInfo.Manufacturer, $winInfo.Model); C=@() }
    @{ A='W';  T='Windows'; S=$winInfo.WindowsCaption; C=@(("Version {0}" -f $winInfo.Version), ("Build {0}" -f $winInfo.BuildNumber)) }
    @{ A='A';  T='Architecture'; S=$winInfo.OSArchitecture; C=@() }
    @{ A='I';  T='Install Date'; S=$winInfo.InstallDate; C=@() }
    @{ A='B';  T='BIOS'; S=("Ver {0} • {1}" -f $winInfo.BIOSVersion, $winInfo.BIOSReleaseDate); C=@() }
    @{ A='U';  T='Last Boot'; S=([string]$winInfo.LastBootUpTime); C=@() }
  )

  $hwCpu       = @($hw.CPU)
  $hwBoard     = @($hw.Motherboard)
  $hwNet       = @($hw.Network)

  $hwGpu = @($hw.GPU) | ForEach-Object {
    [PSCustomObject]@{
      Name = $_.Name
      DriverVersion = $_.DriverVersion
      VideoProcessor = $_.VideoProcessor
      AdapterRAM_GB = (BytesToGB $_.AdapterRAM)
    }
  }
  $hwDisk = @($hw.DiskDrives) | ForEach-Object {
    [PSCustomObject]@{
      Model = $_.Model
      InterfaceType = $_.InterfaceType
      MediaType = $_.MediaType
      Size_GB = (BytesToGB $_.Size)
      SerialNumber = $_.SerialNumber
    }
  }
  $hwRamModules = @($hw.RAMModules) | ForEach-Object {
    [PSCustomObject]@{
      Manufacturer = $_.Manufacturer
      PartNumber = $_.PartNumber
      Speed = $_.Speed
      Capacity_GB = (BytesToGB $_.Capacity)
      ConfiguredClockSpeed = $_.ConfiguredClockSpeed
    }
  }
  $hwSummary = @([PSCustomObject]@{ Item='Total RAM'; Value=$hw.RAMTotalGB })

  $driversTop = $drivers | Select-Object -First $MaxDrivers DeviceClass, DeviceName, DriverProviderName, DriverVersion, DriverDate, InfName
  $updatesTop = $updates | Select-Object -First $MaxUpdates HotFixID, Description, InstalledBy, InstalledOn

  # Windows card content
  $cardWindowsContent =
    (To-RowCardsHtml 'Windows Info' $winItems {
      param($x)
      @{
        Avatar = $x.A
        Title  = $x.T
        Sub    = $x.S
        Chips  = $x.C
      }
    } 'ไม่มีข้อมูล Windows') +
    "<div class='mini-title'>หมายเหตุ</div>" +
    "<div class='mini-muted'>$(HtmlEscape 'Windows Version/Build คือเวอร์ชันที่ติดตั้งในเครื่องตอนนี้ (current installed).')</div>"

  # Hardware card content
  $cardHardwareContent =
    (To-RowCardsHtml 'CPU' $hwCpu {
      param($x)
      @{
        Avatar = 'C'
        Title  = $x.Name
        Sub    = ("{0} • Cores {1} • Threads {2} • {3} MHz" -f $x.Manufacturer, $x.NumberOfCores, $x.NumberOfLogicalProcessors, $x.MaxClockSpeed)
        Chips  = @()
      }
    } 'ไม่มีข้อมูล CPU') +
    (To-RowCardsHtml 'Motherboard' $hwBoard {
      param($x)
      @{
        Avatar = 'M'
        Title  = ("{0} {1}" -f $x.Manufacturer, $x.Product)
        Sub    = ("S/N: {0} • Ver: {1}" -f $x.SerialNumber, $x.Version)
        Chips  = @()
      }
    } 'ไม่มีข้อมูล Motherboard') +
    (To-RowCardsHtml 'GPU' $hwGpu {
      param($x)
      @{
        Avatar = 'G'
        Title  = $x.Name
        Sub    = ("{0} • Driver {1}" -f $x.VideoProcessor, $x.DriverVersion)
        Chips  = @(
          ("VRAM {0} GB" -f $x.AdapterRAM_GB)
        )
      }
    } 'ไม่มีข้อมูล GPU') +
    (To-RowCardsHtml 'RAM Summary' $hwSummary {
      param($x)
      @{
        Avatar = 'R'
        Title  = $x.Item
        Sub    = "Installed memory"
        Chips  = @(
          ("{0} GB" -f $x.Value)
        )
      }
    } 'ไม่มีข้อมูล RAM') +
    (To-RowCardsHtml 'RAM Modules' $hwRamModules {
      param($x)
      @{
        Avatar = 'R'
        Title  = ("{0} {1}" -f $x.Manufacturer, $x.PartNumber)
        Sub    = ("Speed {0} • Config {1}" -f $x.Speed, $x.ConfiguredClockSpeed)
        Chips  = @(
          ("{0} GB" -f $x.Capacity_GB)
        )
      }
    } 'ไม่มีข้อมูล RAM Modules') +
    (To-RowCardsHtml 'Disk Drives' $hwDisk {
      param($x)
      @{
        Avatar = 'D'
        Title  = $x.Model
        Sub    = ("{0} • {1}" -f $x.InterfaceType, $x.MediaType)
        Chips  = @(
          ("{0} GB" -f $x.Size_GB),
          ("S/N {0}" -f $x.SerialNumber)
        )
      }
    } 'ไม่มีข้อมูล Disk') +
    (To-RowCardsHtml 'Network (top 30)' $hwNet {
      param($x)
      @{
        Avatar = 'N'
        Title  = $x.Name
        Sub    = ("MAC {0}" -f $x.MACAddress)
        Chips  = @(
          ($(if($x.NetEnabled){'Enabled'}else{'Disabled'})),
          ($(if($x.Speed){("Speed {0}" -f $x.Speed)}else{'Speed N/A'}))
        )
      }
    } 'ไม่มีข้อมูล Network')

  # Drivers card content
  $cardDriversContent =
    "<div class='mini-muted'>$(StatusDot $levelDrivers)Driver ในรายงานนี้คือเวอร์ชันที่ติดตั้งอยู่ (installed). ถ้าจะเช็คว่า latest ต้องเทียบเว็บผู้ผลิต</div>" +
    (To-RowCardsHtml ("Drivers (first {0})" -f $MaxDrivers) $driversTop {
      param($x)
      $dd = ""
      try { if ($x.DriverDate) { $dd = (Get-Date $x.DriverDate -Format 'yyyy-MM-dd') } } catch { $dd = "" }
      @{
        Avatar = 'D'
        Title  = $x.DeviceName
        Sub    = ("{0} • {1}" -f $x.DeviceClass, $x.DriverProviderName)
        Chips  = @(
          ("v{0}" -f $x.DriverVersion),
          ($(if($dd){$dd}else{'date n/a'})),
          ($x.InfName)
        )
      }
    } 'ไม่มีข้อมูล Drivers')

  # Updates card content
  $cardUpdatesContent =
    "<div class='mini-muted'>$(StatusDot $levelUpdates)แสดงรายการอัปเดตที่ติดตั้งแล้ว (installed updates) จาก Get-HotFix</div>" +
    (To-RowCardsHtml ("Windows Updates (installed, first {0})" -f $MaxUpdates) $updatesTop {
      param($x)
      $d = ""
      try { if ($x.InstalledOn) { $d = (Get-Date $x.InstalledOn -Format 'yyyy-MM-dd') } } catch { $d = "" }
      @{
        Avatar = 'U'
        Title  = $x.HotFixID
        Sub    = $x.Description
        Chips  = @(
          ($(if($d){$d}else{'date n/a'})),
          ($(if($x.InstalledBy){("by {0}" -f $x.InstalledBy)}else{'by n/a'}))
        )
      }
    } 'ไม่มีข้อมูล Updates')

  # Build cards
  # Default collapsed: Drivers + Updates (true), Windows + Hardware (false)
  $cardsHtml = @()
  $cardsHtml += (Card -id 'win' -title 'Windows' -subtitle 'Version / Build / BIOS' -theme 'theme-blue' `
    -iconHtml "<iconify-icon class='ico' icon='bi:windows' width='28' height='28'></iconify-icon>" -contentHtml $cardWindowsContent -collapsed:$false)

  $cardsHtml += (Card -id 'hw' -title 'Hardware' -subtitle 'CPU / RAM / GPU / Disk / Network' -theme 'theme-green' `
    -iconHtml "<iconify-icon class='ico' icon='mdi:cpu-64-bit' width='28' height='28'></iconify-icon>" -contentHtml $cardHardwareContent -collapsed:$false)

  $cardsHtml += (Card -id 'drv' -title 'Drivers' -subtitle 'Installed driver versions' -theme 'theme-purple' `
    -iconHtml "<iconify-icon class='ico' icon='mdi:cog-outline' width='28' height='28'></iconify-icon>" -contentHtml $cardDriversContent -collapsed:$true)

  $cardsHtml += (Card -id 'upd' -title 'Windows Updates' -subtitle 'Installed update history' -theme 'theme-yellow' `
    -iconHtml "<iconify-icon class='ico' icon='mdi:update' width='28' height='28'></iconify-icon>" -contentHtml $cardUpdatesContent -collapsed:$true)

  $htmlPath = Join-Path $outDir 'Report.html'

  $finalHtml = @"
<!doctype html>
<html lang='th'>
<head>
  <meta charset='utf-8'>
  <meta name='viewport' content='width=device-width, initial-scale=1'>
  <title>Check Hardware Report</title>

  <link href='$bootstrap' rel='stylesheet'>
  <link rel='preconnect' href='https://fonts.googleapis.com'>
  <link rel='preconnect' href='https://fonts.gstatic.com' crossorigin>
  <link href='https://fonts.googleapis.com/css2?family=Kanit:wght@300;400;500;600;700;800;900&display=swap' rel='stylesheet'>

  <!-- Iconify (icons via URL/CDN) -->
  <script src='https://cdn.jsdelivr.net/npm/iconify-icon@2/dist/iconify-icon.min.js'></script>

  <!-- Tippy tooltip -->
  <link rel='stylesheet' href='https://unpkg.com/tippy.js@6/dist/tippy.css'>
  <script src='https://unpkg.com/@popperjs/core@2'></script>
  <script src='https://unpkg.com/tippy.js@6'></script>

  <style>
$themeCss
  </style>
</head>
<body>
  <div class='container py-4'>
    <div class='hero'>
      <div class='d-flex justify-content-between align-items-start flex-wrap gap-2'>
        <div>
          <h1 class='h3'>Hardware & Drivers Report</h1>
          <div class='meta'>ผู้จัดทำ: <b>flukekazo55</b></div>
          <div class='meta'>Generated: <b>$(HtmlEscape $report.GeneratedAt)</b></div>
        </div>
        <div class='d-flex gap-2'>
          <a class='btn btn-outline-primary btn-sm' href='Report.json'>Report.json</a>
          <a class='btn btn-outline-secondary btn-sm' href='RunLog.txt'>RunLog.txt</a>
        </div>
      </div>

      <div class='meta mt-2'>
        <span class='badge-soft'>รายงานนี้เน้น “ข้อมูลในเครื่องตอนนี้” (current installed)</span>
      </div>
    </div>

    <div class='grid'>
      $($cardsHtml -join "`n")
    </div>

    <div class='footer'>ผู้จัดทำ: <b>flukekazo55</b> • Read-only collection</div>
  </div>

  <script>
    // Tooltips
    try{
      tippy('.has-tip', {
        theme: 'light-border',
        animation: 'shift-away',
        delay: [250, 0],
        placement: 'top',
        maxWidth: 520
      });
    }catch(e){}

    // Collapse / Expand cards
    function setCollapsed(card, collapsed){
      card.classList.toggle('is-collapsed', collapsed);
      card.setAttribute('data-collapsed', collapsed ? 'true' : 'false');

      const head = card.querySelector('.m-head');
      if(head){ head.setAttribute('aria-expanded', collapsed ? 'false' : 'true'); }

      const btnText = card.querySelector('.m-toggle-text');
      if(btnText){ btnText.textContent = collapsed ? 'Show' : 'Hide'; }
    }

    function initCards(){
      document.querySelectorAll('.m-card').forEach(card=>{
        const init = (card.getAttribute('data-collapsed') === 'true');
        if(init) setCollapsed(card, true);

        const head = card.querySelector('.m-head');
        const btn  = card.querySelector('.m-toggle');

        function toggle(){
          const isCollapsed = card.classList.contains('is-collapsed');
          setCollapsed(card, !isCollapsed);
        }

        if(head){
          head.addEventListener('click', (e)=>{
            // if click on a link inside head (rare), ignore
            if(e.target && e.target.closest && e.target.closest('a')) return;
            toggle();
          });
          head.addEventListener('keydown', (e)=>{
            if(e.key === 'Enter' || e.key === ' '){
              e.preventDefault();
              toggle();
            }
          });
        }
        if(btn){
          btn.addEventListener('click', (e)=>{
            e.preventDefault();
            e.stopPropagation();
            toggle();
          });
        }
      });
    }
    initCards();
  </script>
</body>
</html>
"@

  $finalHtml | Out-File -FilePath $htmlPath -Encoding UTF8

  Write-Ui "Done. Output: $outDir" Green
  Write-Ui "Opening report..." Green
  try { Start-Process $htmlPath | Out-Null } catch { Write-Log -Level 'ERROR' -Message ("Open HTML failed: {0}" -f $_.Exception.Message) }

  exit 0
}
catch {
  Write-Log -Level 'ERROR' -Message ("Script failed: {0}" -f $_.Exception.Message)
  exit 1
}
