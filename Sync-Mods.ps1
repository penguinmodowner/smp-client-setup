[CmdletBinding()]
param(
    [string]$Profile,
    [switch]$Check,
    [string]$OfficialZip,
    [string]$InstancesRoot,
    [switch]$MakeImport,
    [string]$ImportDirectory
)

$ErrorActionPreference = 'Stop'
$lock = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'client-lock.json') -Encoding UTF8 -Raw | ConvertFrom-Json
$legendaryRules = Join-Path $PSScriptRoot 'mythsandlegends.toml'
$legendaryRulesPath = 'config/mythsandlegends/config.toml'
function Get-InstancesRoot {
    if ($InstancesRoot) { return [IO.Path]::GetFullPath($InstancesRoot) }
    $storage = Join-Path $env:APPDATA 'CurseForge\storage.json'
    if ([IO.File]::Exists($storage)) {
        try {
            $data = [IO.File]::ReadAllText($storage) | ConvertFrom-Json
            $settings = $data.'minecraft-settings'
            if ($settings -is [string]) { $settings = $settings | ConvertFrom-Json }
            if ($settings.minecraftRoot -and [IO.Path]::IsPathRooted($settings.minecraftRoot)) {
                return (Join-Path $settings.minecraftRoot 'Instances')
            }
        } catch {
            # CurseForge can briefly rewrite its settings during first-time setup.
        }
    }
    return (Join-Path $env:USERPROFILE 'curseforge\minecraft\Instances')
}
function Get-ProfileRank($Metadata, [string]$Folder) {
    if ($Metadata.gameVersion -ne $lock.game -or
        $Metadata.baseModLoader.name -ne "$($lock.loader)-$($lock.game)" -or
        $Metadata.isValid -eq $false) { return 0 }
    $pack = $Metadata.installedModpack
    if ($pack.addonID -eq 1210677 -or $Metadata.projectID -eq 1210677) {
        if ($pack.installedFile.id -eq 9916857 -or
            (-not $pack.installedFile.id -and $Metadata.fileID -eq 9916857)) { return 3 }
        return 0
    }
    if ($Metadata.manifest.name -eq 'COBBLEVERSE' -and $Metadata.manifest.version -eq '1.8.1-CF') { return 2 }
    # Shared exports can rename their manifest. Match independent pack-specific files.
    if ([IO.File]::Exists((Join-Path $Folder 'datapacks/COBBLEVERSE-DP-v23-CF.zip')) -and
        [IO.File]::Exists((Join-Path $Folder 'mods/Cobblemon-fabric-1.8.4+1.21.1.jar'))) { return 1 }
    return 0
}
function Find-Profile([switch]$NewInstall) {
    $root = Get-InstancesRoot
    if (-not [IO.Directory]::Exists($root)) { return }
    $matchesFound = foreach ($dir in (Get-ChildItem -LiteralPath $root -Directory)) {
        $json = Join-Path $dir.FullName 'minecraftinstance.json'
        if (-not [IO.File]::Exists($json)) { continue }
        try { $meta = [IO.File]::ReadAllText($json) | ConvertFrom-Json } catch { continue }
        $rank = Get-ProfileRank $meta $dir.FullName
        if (-not $rank -or -not [IO.Directory]::Exists((Join-Path $dir.FullName 'mods'))) { continue }
        if ($NewInstall) {
            if ($rank -ne 3 -or -not $meta.isValid -or -not [IO.File]::Exists((Join-Path $dir.FullName 'manifest.json'))) { continue }
            # Use CurseForge's completed mod registrations, so a missing bundled file
            # such as TM Craft can still be repaired by the next stage.
            $registered = @{}
            foreach ($addon in $meta.installedAddons) { $registered["$($addon.addonID)/$($addon.installedFile.id)"] = $true }
            $incomplete = $false
            if (-not $meta.manifest.files) { continue }
            foreach ($entry in $meta.manifest.files) {
                if ($entry.required -ne $false -and -not $registered.ContainsKey("$($entry.projectID)/$($entry.fileID)")) {
                    $incomplete = $true
                    break
                }
            }
            if ($incomplete) { continue }
        }
        [pscustomobject]@{ Rank=$rank; Path=$dir.FullName; Name=$meta.name }
    }
    return ($matchesFound | Sort-Object @{Expression='Rank';Descending=$true}, Path | Select-Object -First 1)
}
function Get-OfficialFile([string]$Url, [string]$Destination) {
    $uri = [uri]$Url
    if ($uri.Scheme -ne 'https' -or $uri.Host -notin 'edge.forgecdn.net','mediafilez.forgecdn.net') {
        throw "Unexpected download address: $Url"
    }
    $client = New-Object System.Net.WebClient
    try {
        $client.Headers['User-Agent'] = 'SMP-Client-Setup/1.0'
        $client.DownloadFile($uri, $Destination)
    } finally { $client.Dispose() }
}
function Assert-OfficialZip([string]$Path) {
    if ((Get-Item -LiteralPath $Path).Length -ne $lock.archiveBytes -or
        (Get-FileHash -LiteralPath $Path -Algorithm SHA1).Hash -ne $lock.archiveSha1) {
        throw "The archive does not match the official 1.8.1 [CF] release. Download it from $($lock.officialPage)"
    }
}
function Read-ZipText($Zip, [string]$Name) {
    $entry = $Zip.GetEntry($Name)
    if ($null -eq $entry) { throw "Missing entry in official ZIP: $Name" }
    $reader = [IO.StreamReader]::new($entry.Open())
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}
function Write-ZipText($Zip, [string]$Name, [string]$Value) {
    $old = $Zip.GetEntry($Name)
    if ($old) { $old.Delete() }
    $writer = [IO.StreamWriter]::new($Zip.CreateEntry($Name).Open(), [Text.UTF8Encoding]::new($false))
    try { $writer.Write($Value) } finally { $writer.Dispose() }
}
function New-ImportZip {
    if ($ImportDirectory) { $dir = [IO.Path]::GetFullPath($ImportDirectory) }
    else {
        # Downloads can be redirected to another drive.
        $folders = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction SilentlyContinue
        $dir = $folders.'{374DE290-123F-4565-9164-39C4925E467B}'
        if ($dir) { $dir = [Environment]::ExpandEnvironmentVariables($dir) }
        else { $dir = Join-Path $env:USERPROFILE 'Downloads' }
    }
    [void][IO.Directory]::CreateDirectory($dir)
    $workZip = Join-Path $dir ([guid]::NewGuid().ToString('N') + '.tmp')
    $disabledFile = $workZip + '.jar'
    try {
        if ($OfficialZip) { [IO.File]::Copy((Get-Item -LiteralPath $OfficialZip).FullName,$workZip) }
        else {
            Write-Host 'Downloading the official Cobbleverse pack to build your import (about 236 MB)...'
            Get-OfficialFile $lock.archiveUrl $workZip
        }
        Assert-OfficialZip $workZip
        Add-Type -AssemblyName System.IO.Compression
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::Open($workZip,[IO.Compression.ZipArchiveMode]::Update)
        try {
            $manifest = (Read-ZipText $zip 'manifest.json') | ConvertFrom-Json
            $manifest.name = 'Cobbleverse SMP'
            $addons = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'import-addons.json') -Raw -Encoding UTF8 | ConvertFrom-Json
            # Store disabled Terralith under its exact inactive filename, regardless
            # of how the app handles an optional manifest project during import.
            $disabled = @($lock.files | Where-Object { $_.path -like 'mods/*.jar.disabled' })
            if ($disabled.Count -ne 1 -or $disabled[0].path -cne 'mods/Terralith_1.21.x_v2.5.8.jar.disabled') { throw 'Unexpected disabled mod inventory.' }
            $disabled = $disabled[0]
            $manifest.files = @($manifest.files | Where-Object { $_.projectID -ne 513688 -and $_.projectID -notin $addons.projectID }) + @($addons)
            Write-ZipText $zip 'manifest.json' (ConvertTo-Json $manifest -Depth 15)
            $prefix = $manifest.overrides + '/'
            Write-ZipText $zip ($prefix + $legendaryRulesPath) ([IO.File]::ReadAllText($legendaryRules))
            $disabledPath = $prefix + $disabled.path
            foreach ($path in @($disabledPath, ($disabledPath -replace '\.disabled$',''))) {
                $old = $zip.GetEntry($path)
                if ($old) { $old.Delete() }
            }
            Get-OfficialFile $disabled.source $disabledFile
            if (-not (Test-ArchiveFile $disabledFile $disabled)) { throw 'The disabled Terralith download failed verification.' }
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$disabledFile,$disabledPath)
            $defaults = $prefix + 'config/defaultoptions/options.txt'
            $options = $prefix + 'options.txt'
            $template = Read-ZipText $zip $defaults
            foreach ($path in @($options,$defaults)) {
                $contents = $template
                if ($zip.GetEntry($path)) { $contents = Read-ZipText $zip $path }
                $lines = @($contents -split '\r?\n' | Where-Object { $_ -ne '' -and $_ -cnotmatch '^(resourcePacks|incompatibleResourcePacks):' }) + $packOptions
                Write-ZipText $zip $path (($lines -join [Environment]::NewLine) + [Environment]::NewLine)
            }
        } finally { $zip.Dispose() }
        $target = Join-Path $dir 'Cobbleverse-SMP-1.8.1.zip'
        while ($true) {
            try { [IO.File]::Move($workZip,$target); break }
            catch [IO.IOException] {
                if (-not [IO.File]::Exists($target)) { throw }
                $target = Join-Path $dir ('Cobbleverse-SMP-1.8.1-' + [guid]::NewGuid().ToString('N').Substring(0,8) + '.zip')
            }
        }
        Write-Host "Import ZIP ready: $target"
        Write-Host 'Open the CurseForge app, choose Minecraft > My Modpacks > Import > Choose .zip file, and select that ZIP.'
        Write-Host 'When CurseForge finishes installing Cobbleverse SMP, click Play.'
    } finally {
        [IO.File]::Delete($disabledFile)
        [IO.File]::Delete($workZip)
    }
}
function Test-ArchiveFile([string]$Path, $Entry) {
    if (-not [IO.File]::Exists($Path)) { return $false }
    if ((Get-Item -LiteralPath $Path).Length -ne $Entry.bytes) { return $false }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $Entry.sha256
}
$packOptions = @(
    'resourcePacks:' + (ConvertTo-Json -InputObject @($lock.resourcePacks) -Compress)
    'incompatibleResourcePacks:' + (ConvertTo-Json -InputObject @($lock.incompatibleResourcePacks) -Compress)
)
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
if ($MakeImport) { New-ImportZip; return }
if (-not $Profile) {
    $found = Find-Profile
    if (-not $found) {
        if ($Check) { throw "No matching Cobbleverse profile in $(Get-InstancesRoot). Run setup to install it." }
        if (-not (Test-Path -LiteralPath 'Registry::HKEY_CLASSES_ROOT\curseforge\shell\open\command')) {
            Write-Host 'Windows could not open CurseForge through its install shortcut. Preparing an import ZIP instead.'
            New-ImportZip
            return
        }
        Write-Host 'Opening CurseForge to install Cobbleverse 1.8.1 [CF]. Leave this window open.'
        Write-Host 'If CurseForge shows its first-run or install prompt, complete it. Keep Minecraft closed until setup finishes.'
        try { Start-Process -FilePath 'curseforge://install?addonId=1210677&fileId=9916857&gameId=432' -ErrorAction Stop }
        catch {
            Write-Host 'The CurseForge install shortcut failed to open. Preparing an import ZIP instead.'
            New-ImportZip
            return
        }
        $deadline = [DateTime]::UtcNow.AddMinutes(45)
        $nextNotice = [DateTime]::UtcNow.AddMinutes(1)
        do {
            Start-Sleep -Seconds 3
            $found = Find-Profile -NewInstall
            if (-not $found -and [DateTime]::UtcNow -ge $nextNotice) {
                Write-Host "Waiting for CurseForge to finish in $(Get-InstancesRoot)..."
                $nextNotice = [DateTime]::UtcNow.AddMinutes(1)
            }
        } while (-not $found -and [DateTime]::UtcNow -lt $deadline)
        if (-not $found) { throw "CurseForge has not finished installing the exact pack. Check Downloads in the app, then rerun setup. Custom folder users can pass -InstancesRoot. $($lock.officialPage)" }
    }
    $Profile = $found.Path
    Write-Host "CurseForge profile: $($found.Name)"
}
$Profile = (Get-Item -LiteralPath $Profile).FullName
$profileMetadata = Join-Path $Profile 'minecraftinstance.json'
if (-not (Test-Path -LiteralPath $profileMetadata -PathType Leaf)) {
    throw "Select the installed CurseForge profile folder containing minecraftinstance.json. Install the base pack here: $($lock.officialPage)"
}
$instance = Get-Content -LiteralPath $profileMetadata -Encoding UTF8 -Raw | ConvertFrom-Json
if ($instance.gameVersion -ne $lock.game -or $instance.baseModLoader.name -ne "$($lock.loader)-$($lock.game)") {
    throw "This setup requires Minecraft $($lock.game) with $($lock.loader). Install the pinned profile from $($lock.officialPage)."
}
if (-not (Get-ProfileRank $instance $Profile)) {
    throw "Select a Cobbleverse 1.8.1 profile. The official download is $($lock.officialPage)"
}

function Get-TargetPath([string]$Relative) {
    if ($Relative -notmatch '^(mods|config|datapacks|resourcepacks|shaderpacks|licenses)/' -or
        $Relative -match '(^|/)\.{1,2}(/|$)|[\\:*?"<>|]') { throw "Invalid pack path: $Relative" }
    return [IO.Path]::Combine($Profile, $Relative.Replace('/', [IO.Path]::DirectorySeparatorChar))
}

$needed = [Collections.Generic.List[object]]::new()
$expectedMods = @{}
Write-Host 'Checking the installed mods and pack content...'
foreach ($file in $lock.files) {
    if ($file.path.StartsWith('mods/')) { $expectedMods[$file.path.Substring(5)] = $true }
    if (-not (Test-ArchiveFile (Get-TargetPath $file.path) $file)) { $needed.Add($file) }
}
foreach ($path in $lock.packPaths) {
    if (-not [IO.File]::Exists((Get-TargetPath $path))) {
        $needed.Add([pscustomobject]@{ path=$path; source='pack'; sha256=$null })
    }
}
if (-not [IO.File]::Exists((Get-TargetPath $legendaryRulesPath))) {
    $needed.Add([pscustomobject]@{ path=$legendaryRulesPath; source='installer'; sha256=$null })
}
$extraMods = @(Get-ChildItem -LiteralPath (Join-Path $Profile 'mods') -File -Filter '*.jar' |
    Where-Object { -not $expectedMods.ContainsKey($_.Name) })
$optionsFile = Join-Path $Profile 'options.txt'
$existingOptions = @()
if ([IO.File]::Exists($optionsFile)) { $existingOptions = [IO.File]::ReadAllLines($optionsFile) }
$changeOptions = @($packOptions | Where-Object { $existingOptions -cnotcontains $_ }).Count -gt 0
if ($extraMods.Count) {
    Write-Host 'These extra active jars will be backed up to match the SMP profile:'
    $extraMods | ForEach-Object { Write-Host "  $($_.Name)" }
}
if ($needed.Count -eq 0 -and -not $extraMods.Count -and -not $changeOptions) {
    Write-Host "Ready to play: $($instance.name) in CurseForge. Verified the mod files, required packs and resource pack order."
    return
}
Write-Host "$($needed.Count) files need repair."
if ($Check) {
    $needed | Select-Object -First 30 | ForEach-Object { Write-Host "  $($_.path)" }
    if ($changeOptions) { Write-Host 'The selected resource packs differ from the SMP profile.' }
    throw 'The profile differs from the SMP installation. Run setup to match it.'
}

$stage = Join-Path $Profile ('.smp-setup-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($stage)
$zip = $null
$backupDir = Join-Path $Profile ('smp-setup-backups/' + [guid]::NewGuid().ToString('N'))
try {
    if (@($needed | Where-Object source -eq 'pack').Count) {
        if (-not $OfficialZip) {
            $OfficialZip = Join-Path $stage 'official.zip'
            Write-Host 'Downloading the official Cobbleverse archive from CurseForge to restore bundled files...'
            Get-OfficialFile $lock.archiveUrl $OfficialZip
        }
        Assert-OfficialZip $OfficialZip
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [IO.Compression.ZipFile]::OpenRead((Get-Item -LiteralPath $OfficialZip).FullName)
    }
    $index = 0
    foreach ($file in $needed) {
        $local = Join-Path $stage "$index.download"
        if ($file.source -eq 'pack') {
            $entry = $zip.GetEntry('overrides/' + $file.path)
            if ($null -eq $entry) { throw "File absent from official archive: $($file.path)" }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $local)
        } elseif ($file.source -eq 'installer') {
            [IO.File]::Copy($legendaryRules,$local)
        } else {
            Write-Host "Downloading $($file.path)"
            Get-OfficialFile $file.source $local
        }
        if ($file.sha256 -and -not (Test-ArchiveFile $local $file)) { throw "Checksum failed for $($file.path). Please retry." }
        $index++
    }
    # Stage and verify every download before editing the profile.
    for ($i=0; $i -lt $needed.Count; $i++) {
        $file = $needed[$i]
        $target = Get-TargetPath $file.path
        $local = Join-Path $stage "$i.download"
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        if ([IO.File]::Exists($target)) {
            if (-not $file.sha256 -or (Test-ArchiveFile $target $file)) { continue }
            $backup = Join-Path $backupDir $file.path
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($backup))
            [IO.File]::Replace($local,$target,$backup)
        } else { [IO.File]::Move($local,$target) }
    }
    foreach ($extra in $extraMods) {
        $backup = Join-Path $backupDir ('mods/' + $extra.Name)
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($backup))
        [IO.File]::Move($extra.FullName,$backup)
    }
    if ($changeOptions) {
        $defaults = Join-Path $Profile 'config/defaultoptions/options.txt'
        if ([IO.File]::Exists($optionsFile)) { $existingOptions = [IO.File]::ReadAllLines($optionsFile) }
        elseif ([IO.File]::Exists($defaults)) { $existingOptions = [IO.File]::ReadAllLines($defaults) }
        else { $existingOptions = @('version:3955') }
        $result = @($existingOptions | Where-Object { $_ -cnotmatch '^(resourcePacks|incompatibleResourcePacks):' }) + $packOptions
        $newOptions = Join-Path $stage 'pack-options.txt'
        [IO.File]::WriteAllLines($newOptions,[string[]]$result,[Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($optionsFile)) {
            [void][IO.Directory]::CreateDirectory($backupDir)
            [IO.File]::Replace($newOptions,$optionsFile,(Join-Path $backupDir 'options.txt'))
        } else { [IO.File]::Move($newOptions,$optionsFile) }
    }
    if ([IO.Directory]::Exists($backupDir)) { Write-Host "Previous files saved in $backupDir" }
    Write-Host "Ready to play: $($instance.name) in CurseForge. Installed or repaired $($needed.Count) files."
} finally {
    if ($zip) { $zip.Dispose() }
    # This private staging folder contains only files created for this run.
    $resolved = (Get-Item -LiteralPath $stage).FullName
    if ([IO.Path]::GetDirectoryName($resolved) -eq $Profile -and [IO.Path]::GetFileName($resolved) -match '^\.smp-setup-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
