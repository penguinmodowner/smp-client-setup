@echo off
setlocal DisableDelayedExpansion
set "PSModulePath=%SystemRoot%\System32\WindowsPowerShell\v1.0\Modules"
set "SMP_SOURCE=%~dp0"
set "SMP_RELEASE=d31c2e9f701904727a0588e515aaa9c6585033bc"
set "SMP_CACHE=%LOCALAPPDATA%\SMPClientSetup\%SMP_RELEASE%"
if not defined LOCALAPPDATA set "SMP_CACHE=%TEMP%\SMPClientSetup\%SMP_RELEASE%"
echo Preparing the Cobbleverse client installer...
powershell.exe -NoLogo -NoProfile -Command ^
  "$ErrorActionPreference='Stop'; try {" ^
  "  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12;" ^
  "  $hashes = @{'Sync-Mods.ps1'='D05DC08C1D9C580728081722ACD7630474D0C9481C10C8C63EA18CF2CA01C8C8'; 'import-addons.json'='388C9BA0548B17841F34A6E9B771DFCC3AA8C9D6233CEAEAFAF14B298310D33B'; 'client-lock.json'='A3378EB2CF0D2150FE272BB88333DA03413D454529AAA28AB834B2F3FC3722DF'};" ^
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
