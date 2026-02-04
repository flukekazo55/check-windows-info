# Check Hardware Report (PowerShell)

Generate a clean, mobile-style HTML report for Windows machine info, hardware inventory, installed drivers, and installed Windows Updates.

> Author: **flukekazo55**  
> Script: `check-hardware-report.ps1` (v3)

---

## Features

- **Collects**
  - Windows version/build + BIOS info
  - Hardware inventory: CPU / RAM / GPU / Disk / Motherboard / Network
  - Installed drivers (PnP Signed Drivers)
  - Installed Windows Updates (Get-HotFix)

- **Report UI (HTML)**
  - Responsive layout (**1 column on mobile, 2 columns on desktop**)
  - **Row-card detail list** (no ugly tables)
  - **Hover tooltip** for long title/subtitle (Tippy.js)
  - **Collapsible cards** (expand/collapse for easier reading)
  - Color palette (ColorHunt): `#F4EEFF #DCD6F7 #A6B1E1 #424874`

- **Outputs**
  - `Report.html` (opens automatically)
  - `Report.json`
  - `RunLog.txt`

---

## Requirements

- Windows 10/11
- PowerShell 5.1+ (Windows PowerShell) or PowerShell 7+
- Internet access (HTML uses CDN for Bootstrap, Iconify, Tippy.js)
- Administrator permission (script auto re-launches as Admin)

---

## Quick Start

1. Save the script as `check-hardware-report.ps1`
2. Run with PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\check-hardware-report.ps1
