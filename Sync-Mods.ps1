[CmdletBinding()]
param(
    [string]$Profile,
    [switch]$Check,
    [string]$OfficialZip
)

$ErrorActionPreference = 'Stop'
$lock = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'client-lock.json') -Encoding UTF8 -Raw | ConvertFrom-Json
if (-not $Profile) {
    $default = Join-Path $env:USERPROFILE 'curseforge\minecraft\Instances\COBBLEVERSE - Pokemon Adventure [Cobblemon]'
    Write-Host 'In CurseForge, open the intended profile and select its menu > Open Folder.'
    if (Test-Path -LiteralPath $default -PathType Container) {
        Write-Host "Press Enter to use $default, or paste a different profile folder."
    }
    $Profile = (Read-Host 'CurseForge profile folder').Trim().Trim('"')
    if (-not $Profile) { $Profile = $default }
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
$pack = $instance.installedModpack
if ($pack.addonID -eq 1210677 -and $pack.installedFile.id -and $pack.installedFile.id -ne 9916857) {
    throw "This is a different Cobbleverse release. Install 1.8.1 [CF] in its own profile: $($lock.officialPage)"
}
if ($pack.addonID -ne 1210677 -and -not (Test-Path -LiteralPath (Join-Path $Profile 'mods/tm-case-1.2.0.jar')) -and
    -not (Test-Path -LiteralPath (Join-Path $Profile 'datapacks/COBBLEVERSE-DP-v23-CF.zip'))) {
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
if ($extraMods.Count) {
    Write-Host 'Extra active jars in this profile:'
    $extraMods | ForEach-Object { Write-Host "  $($_.Name)" }
    throw 'Use a separate copy of the official profile, or move the listed extra jars out of its mods folder and retry.'
}
if ($needed.Count -eq 0) {
    Write-Host 'Verified: all 151 active mods, the disabled mod, required packs, and packaged supporting files are present.'
    return
}
Write-Host "$($needed.Count) files need repair."
if ($Check) {
    $needed | Select-Object -First 30 | ForEach-Object { Write-Host "  $($_.path)" }
    throw 'Check completed with missing or mismatched files. Run without -Check to repair.'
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
    if ([IO.Directory]::Exists($backupDir)) { Write-Host "Replaced originals saved in $backupDir" }
    Write-Host "Installed or repaired $($needed.Count) files. You can now launch this profile in CurseForge."
} finally {
    if ($zip) { $zip.Dispose() }
    # This private staging folder contains only files created for this run.
    $resolved = (Get-Item -LiteralPath $stage).FullName
    if ([IO.Path]::GetDirectoryName($resolved) -eq $Profile -and [IO.Path]::GetFileName($resolved) -match '^\.smp-setup-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
