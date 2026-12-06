@echo off
setlocal DisableDelayedExpansion
set "PSModulePath=%SystemRoot%\System32\WindowsPowerShell\v1.0\Modules"
set "SMP_SOURCE=%~dp0"
set "SMP_RELEASE=5e9ee4a7bec4a3fd3d90de912279c51fa9c7ead8"
set "SMP_CACHE=%LOCALAPPDATA%\SMPClientSetup\%SMP_RELEASE%"
if not defined LOCALAPPDATA set "SMP_CACHE=%TEMP%\SMPClientSetup\%SMP_RELEASE%"
echo Preparing the Cobbleverse client installer...
powershell.exe -NoLogo -NoProfile -Command ^
  "$ErrorActionPreference='Stop'; try {" ^
  "  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12;" ^
  "  $hashes = @{'Sync-Mods.ps1'='F55C11CE6D52D118222AE648523C1E9EAE15079384865CF7BF38DA4F08282EC9'; 'import-addons.json'='BCFF05EC38DB11F657D83D1DA7A53401D27FDFAE25E350B68559EE58C1BA554B'; 'client-lock.json'='8014867CDE0F0A8864EE09CA0B3D8BF1CBB4EACA6D2480786020FDDAAE947EC6'; 'mythsandlegends.toml'='0A1EB0BE18341F8863829154FC4F9188D75681E188FDE790E15B6A04868EDFC8'};" ^
  "  function Matches($path, $hash) { if ([IO.File]::Exists($path)) { return ((Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash -eq $hash) }; return $false }" ^
  "  [void][IO.Directory]::CreateDirectory($env:SMP_CACHE);" ^
  "  foreach ($name in $hashes.Keys) {" ^
  "    $dest = Join-Path $env:SMP_CACHE $name; $hash = $hashes[$name];" ^
  "    if (Matches $dest $hash) { continue };" ^
  "    $local = Join-Path $env:SMP_SOURCE $name; $tmp = Join-Path $env:SMP_CACHE ([Guid]::NewGuid().ToString());" ^
  "    try {" ^
  "      if (Matches $local $hash) { [IO.File]::Copy($local,$tmp) } else {" ^
  "        $url='https://raw.githubusercontent.com/penguinmodowner/smp-client-setup/'+$env:SMP_RELEASE+'/'+$name;" ^
  "        $client=New-Object Net.WebClient; try { $client.Headers['User-Agent']='SMP-Client-Setup'; $client.DownloadFile($url,$tmp) } finally { $client.Dispose() }" ^
  "      };" ^
  "      if (!(Matches $tmp $hash)) { throw ('Download failed verification: '+$name) };" ^
  "      Unblock-File -LiteralPath $tmp;" ^
  "      try { if ([IO.File]::Exists($dest)) { [IO.File]::Replace($tmp,$dest,($tmp+'.bak')) } else { [IO.File]::Move($tmp,$dest) } }" ^
  "      catch { if (!(Matches $dest $hash)) { throw } }" ^
  "    } finally { [IO.File]::Delete($tmp); [IO.File]::Delete(($tmp+'.bak')) }" ^
  "  }" ^
  "} catch { [Console]::Error.WriteLine($_.Exception.Message); exit 1 }"
if errorlevel 1 goto failed
powershell.exe -NoLogo -NoProfile -ExecutionPolicy RemoteSigned -File "%SMP_CACHE%\Sync-Mods.ps1" %*
set "SMP_EXIT=%ERRORLEVEL%"
goto finish
:failed
set "SMP_EXIT=1"
:finish
pause
exit /b %SMP_EXIT%
