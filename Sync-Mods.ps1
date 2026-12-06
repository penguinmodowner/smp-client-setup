[CmdletBinding()]
param(
    [string]$Profile,
    [switch]$Check,
    [string]$OfficialZip,
    [string]$InstancesRoot
)

$ErrorActionPreference = 'Stop'
$lock = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'client-lock.json') -Encoding UTF8 -Raw | ConvertFrom-Json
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
if (-not $Profile) {
    $found = Find-Profile
    if (-not $found) {
        if ($Check) { throw "No matching Cobbleverse profile in $(Get-InstancesRoot). Run setup to install it." }
        if (-not (Test-Path -LiteralPath 'Registry::HKEY_CLASSES_ROOT\curseforge\shell\open\command')) {
            throw 'Install the CurseForge Windows app, enable Minecraft, and run setup again: https://www.curseforge.com/download/app'
        }
        Write-Host 'Opening CurseForge to install Cobbleverse 1.8.1 [CF]. Leave this window open.'
        Write-Host 'If CurseForge shows its first-run or install prompt, complete it. Keep Minecraft closed until setup finishes.'
        Start-Process -FilePath 'curseforge://install?addonId=1210677&fileId=9916857&gameId=432'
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
function Test-ArchiveFile([string]$Path, $Entry) {
    if (-not [IO.File]::Exists($Path)) { return $false }
    if ((Get-Item -LiteralPath $Path).Length -ne $Entry.bytes) { return $false }
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $Entry.sha256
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
$extraMods = @(Get-ChildItem -LiteralPath (Join-Path $Profile 'mods') -File -Filter '*.jar' |
    Where-Object { -not $expectedMods.ContainsKey($_.Name) })
$optionsFile = Join-Path $Profile 'options.txt'
$packOptions = @(
    'resourcePacks:' + (ConvertTo-Json -InputObject @($lock.resourcePacks) -Compress)
    'incompatibleResourcePacks:' + (ConvertTo-Json -InputObject @($lock.incompatibleResourcePacks) -Compress)
)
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
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    if (@($needed | Where-Object source -eq 'pack').Count) {
        if (-not $OfficialZip) {
            $OfficialZip = Join-Path $stage 'official.zip'
            Write-Host 'Downloading the official Cobbleverse archive from CurseForge to restore bundled files...'
            Get-OfficialFile $lock.archiveUrl $OfficialZip
        }
        if ((Get-Item -LiteralPath $OfficialZip).Length -ne $lock.archiveBytes -or
            (Get-FileHash -LiteralPath $OfficialZip -Algorithm SHA1).Hash -ne $lock.archiveSha1) {
            throw "The archive does not match the official 1.8.1 [CF] release. Download it from $($lock.officialPage)"
        }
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
