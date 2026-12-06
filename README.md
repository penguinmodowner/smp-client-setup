# SMP client installer for Windows

**[Download the installer ZIP](https://github.com/penguinmodowner/smp-client-setup/archive/refs/heads/main.zip)**. Close Minecraft, right-click the ZIP, choose **Extract All**, then open the extracted folder and double-click **Setup-Windows.cmd**.

**To import directly in CurseForge**, double-click **Create-CurseForge-Import.cmd** in the extracted folder. It builds **Cobbleverse-SMP-1.8.1.zip** in Downloads using the official pack and your SMP add-ons. When it prints **Import ZIP ready**, go to **CurseForge > Minecraft > My Modpacks > Import > Choose .zip file**, select the ZIP it just created, and wait for **Cobbleverse SMP** to show **Play**. The GitHub download contains the installer. The ZIP created in Downloads is the one CurseForge imports.

You can also paste this single line into **Command Prompt** or **PowerShell**:

```text
powershell.exe -NoProfile -Command "try { Set-Location -LiteralPath ([IO.Path]::GetTempPath()); (New-Object Net.WebClient).DownloadFile('https://raw.githubusercontent.com/penguinmodowner/smp-client-setup/main/Setup-Windows.cmd', (Join-Path (Get-Location) 'Setup-Cobbleverse.cmd')); .\Setup-Cobbleverse.cmd } catch { throw }"
```

If the earlier curl command downloaded the file and then said it was not recognized, run these two lines in the same Command Prompt, pressing Enter after each:

```bat
cd /d "%TEMP%"
Setup-Cobbleverse.cmd
```

The installer finds the Minecraft location configured in CurseForge. If your PC already has a matching profile, it updates that profile. On a fresh setup it asks the CurseForge app to install **Cobbleverse 1.8.1 [CF]**, waits for the app to register it, and finishes installing the SMP additions. If Windows cannot open the CurseForge shortcut, setup creates the import ZIP automatically. Leave the command window open. If CurseForge displays a first-run or install prompt, complete it in the app.

When the window says **Ready to play**, open the profile named there in **My Modpacks in CurseForge** and select **Play**. Use the multiplayer address supplied by the server owner.

The CurseForge Windows app must be installed. [Get CurseForge](https://www.curseforge.com/download/app) | [Official Cobbleverse release](https://www.curseforge.com/minecraft/modpacks/cobbleverse-cobblemon/files/9916857)

## What the installer matches

- Minecraft Java 1.21.1, Fabric 0.19.5, 151 enabled mod jars and one disabled jar.
- The 14 SMP add-ons, including Myths and Legends 2.0.0, Essential and TM Case, and bundled dependencies including TM Craft 1.4.19+1.8.4.
- The pinned data and resource packs, the host's resource pack selection and order, and the presence of the official shipped settings and shader files.

Downloads come from the official CurseForge file servers. A missing bundled file can require the full official archive (about 236 MB). Existing settings in the profile are preserved except for the two resource pack selection fields. Extra active jars and replaced archives are saved in the profile's `smp-setup-backups` folder. The installer does not copy accounts, worlds, or personal files from the host.

Myths and Legends uses natural encounters on this SMP. Right-click summoning is disabled, and each eligible loot source has one tenth of its default chance to roll a mod item. Imports include these rules for single-player. Setup also supplies them to existing profiles that have no configuration for this mod.

If you installed an earlier SMP profile, close Minecraft and run the latest **Setup-Windows.cmd** once. It moves Cobblemon: Extra Structures to the profile backup folder.

## Optional commands

Run these in Command Prompt or PowerShell from the extracted installer folder.

```bat
.\Setup-Windows.cmd -Check
.\Setup-Windows.cmd -Profile "D:\Games\CurseForge\minecraft\Instances\My Cobbleverse"
.\Setup-Windows.cmd -InstancesRoot "D:\Games\CurseForge\minecraft\Instances"
```

`-Check` reports differences without changing the game profile. For an unusual custom location that CurseForge does not expose through its local settings, use `-InstancesRoot`. To supply the officially downloaded **1.8.1 [CF]** ZIP yourself, add `-OfficialZip "C:\Downloads\COBBLEVERSE-1.8.1-CF.zip"`.

The Windows launcher verifies the setup script and file inventory using pinned SHA-256 hashes. The PowerShell source and inventory are also available here for inspection. Cobbleverse and its content belong to their creators.
