param([string]$OutputDirectory = "$env:USERPROFILE\Downloads\CodexUSB")
$DriveLetter = 'G'
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0
function Say([string]$Message) { Write-Host $Message -ForegroundColor Cyan }
function Get-Target([string]$Letter) {
    $partition = Get-Partition -DriveLetter $Letter -ErrorAction Stop
    $disk = Get-Disk -Number $partition.DiskNumber -ErrorAction Stop
    if ($disk.BusType -ne 'USB' -or $disk.IsBoot -or $disk.IsSystem) {
        throw "Drive ${Letter}: is not an independently identified USB disk. Refusing to continue."
    }
    if ($disk.Size -lt 10GB -or $disk.LogicalSectorSize -ne 512) {
        throw 'A USB disk of at least 10 GiB with 512-byte logical sectors is required.'
    }
    return $disk
}
function Wsl-Path([string]$Path) {
    $result = & wsl.exe -d archlinux -u root --exec wslpath -a -u $Path
    if ($LASTEXITCODE -ne 0) { throw "WSL could not translate $Path" }
    return (($result | Out-String) -replace [char]0, '').Trim()
}
try {
    Say 'Arch Linux / Codex Recovery USB - Windows image builder'
    Write-Host 'This builder creates an image file. It does not erase or write to any physical disk.'
    Write-Host "Target is locked to drive G: for this build."
    $disk = Get-Target $DriveLetter
    $disk | Format-List Number,FriendlyName,SerialNumber,UniqueId,BusType,Size,LogicalSectorSize | Out-Host
    Write-Host ("Capacity: {0:N2} GiB" -f ($disk.Size / 1GB))
    if ((Read-Host "Type $DriveLetter to confirm this is the USB you intend to use") -cne $DriveLetter) {
        throw 'Cancelled. No USB changes were made.'
    }
    $OutputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
    if ($OutputDirectory -notmatch '^[A-Za-z]:\\') { throw 'Choose a local Windows output directory.' }
    $outDrive = $OutputDirectory.Substring(0,1).ToUpperInvariant()
    $outPartition = Get-Partition -DriveLetter $outDrive -ErrorAction Stop
    if ($outPartition.DiskNumber -eq $disk.Number) { throw 'The output must not be on the target USB disk.' }
    $outVolume = Get-Volume -DriveLetter $outDrive
    if ($outVolume.FileSystem -ne 'NTFS') { throw 'Use an NTFS output drive for the large image file.' }
    $need = [uint64]$disk.Size + 18GB
    $outFree = ([IO.DriveInfo]::new($outDrive + ':\')).AvailableFreeSpace
    if ($outFree -lt $need) { throw ("Allow at least {0:N1} GiB free on the output drive." -f ($need / 1GB)) }
    $systemFree = ([IO.DriveInfo]::new($env:SystemDrive + '\')).AvailableFreeSpace
    if ($systemFree -lt 18GB) { throw 'Allow at least 18 GiB on the Windows system drive for WSL working files.' }
    New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
    if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
        throw 'WSL is not available. Enable/install WSL 2 in Windows, reboot, and rerun this builder.'
    }
    $list = & wsl.exe --list --quiet 2>$null
    $names = (($list | Out-String) -replace [char]0, '') -split '[\r\n]+' | ForEach-Object { $_.Trim() }
    if ($names -notcontains 'archlinux') {
        Say 'The official Arch Linux WSL distribution is required to build the image.'
        if ((Read-Host 'Install Arch WSL now? Type YES') -cne 'YES') { throw 'Cancelled.' }
        & wsl.exe --install -d archlinux --no-launch
        if ($LASTEXITCODE -ne 0) { throw 'WSL installation did not finish. Run this launcher as administrator, follow Windows instructions, reboot if required, and rerun.' }
        Write-Host 'If Windows requested a reboot, reboot before continuing.'
    } else {
        Write-Host 'An existing archlinux WSL distribution will be used.'
        if ((Read-Host 'Allow pacman to update this WSL build environment and install image-builder tools? Type YES') -cne 'YES') { throw 'Cancelled.' }
    }
    $kernel = & wsl.exe -d archlinux -u root --exec uname -r
    if ($LASTEXITCODE -ne 0 -or (($kernel | Out-String) -notmatch 'WSL2|microsoft-standard')) {
        throw 'Arch WSL 2 is not ready. Reboot if necessary; use wsl --set-version archlinux 2 if it is WSL 1.'
    }
    $scriptPath = Wsl-Path (Join-Path $PSScriptRoot 'build-arch.sh')
    $image = Join-Path $OutputDirectory ("Codex-Rescue-{0}.img" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $imagePath = Wsl-Path $image
    Write-Host ("Build log: " + $image + ".build.log")
    Say 'Building a UEFI image. Downloads and filesystem construction may take a while.'
    Write-Host 'When asked, set a root password for the recovery USB (not your Windows password).'
    & wsl.exe -d archlinux -u root --exec bash $scriptPath ([string]$disk.Size) $imagePath
    if ($LASTEXITCODE -ne 0) { throw ("The Linux builder stopped. No physical USB was written. If present, send this log: " + $image + ".build.log") }
    $item = Get-Item -LiteralPath $image
    if ($item.Length -ne $disk.Size) { throw 'Image size does not match USB size. Do not flash it.' }
    # Re-check identity; never direct the user to flash a changed device.
    $currentDisk = Get-Target $DriveLetter
    if ($currentDisk.Number -ne $disk.Number -or $currentDisk.Size -ne $disk.Size -or
        $currentDisk.UniqueId -ne $disk.UniqueId -or $currentDisk.SerialNumber -ne $disk.SerialNumber) {
        throw 'Image was built, but the G: device changed. Do not flash until its identity is verified again.'
    }
    Say 'Image built successfully.'
    Write-Host $image
    Write-Host 'Next: open Rufus (https://rufus.ie/), select your verified USB and this image.'
    Write-Host 'Writing the image ERASES the entire selected USB. Double-check model, capacity and device.'
    Write-Host 'If asked, select DD/raw image mode. Do not choose any internal disk.'
    Write-Host 'Boot via the UEFI USB entry with Secure Boot disabled (unsigned Arch bootloader).'
    Write-Host 'A wired internet connection is required for Codex. Login is required each boot.'
    Start-Process explorer.exe -ArgumentList ('/select,"' + $image + '"')
} catch {
    Write-Host ("Stopped: " + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
