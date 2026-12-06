# SMP client installer for Windows

**[Download Setup-Windows.cmd](https://github.com/penguinmodowner/smp-client-setup/raw/refs/heads/main/Setup-Windows.cmd)** and double-click it. You can save this single file anywhere. Close Minecraft first.

Or close Minecraft, open **Command Prompt** on the PC where you play, and paste this line:

```bat
curl.exe -fL "https://raw.githubusercontent.com/penguinmodowner/smp-client-setup/main/Setup-Windows.cmd" -o "%TEMP%\Setup-Cobbleverse.cmd" && "%TEMP%\Setup-Cobbleverse.cmd"
```

The installer finds the Minecraft location configured in CurseForge. If your PC already has a matching profile, it updates that profile. On a fresh setup it asks the CurseForge app to install **Cobbleverse 1.8.1 [CF]**, waits for the app to register it, and finishes installing the SMP additions. Leave the command window open. If CurseForge displays a first-run or install prompt, complete it in the app.

When the window says **Ready to play**, open the profile named there in **CurseForge → My Modpacks** and select **Play**. Use the multiplayer address supplied by the server owner.

The CurseForge Windows app must be installed. [Get CurseForge](https://www.curseforge.com/download/app) · [Official Cobbleverse release](https://www.curseforge.com/minecraft/modpacks/cobbleverse-cobblemon/files/9916857)

## What the installer matches

- Minecraft Java 1.21.1, Fabric 0.19.5, 151 enabled mod jars and one disabled jar.
- The 14 SMP add-ons, including Essential and TM Case, and bundled dependencies including TM Craft 1.4.19+1.8.4.
- The pinned data and resource packs, the host's resource pack selection and order, and the presence of the official shipped settings and shader files.

Downloads come from the official CurseForge file servers. A missing bundled file can require the full official archive (about 236 MB). Existing settings in the profile are preserved except for the two resource pack selection fields. Extra active jars and replaced archives are saved in the profile's `smp-setup-backups` folder. The installer does not copy accounts, worlds, or personal files from the host.

## Optional commands

Run these in Command Prompt from the folder where you saved the launcher.

```bat
Setup-Windows.cmd -Check
Setup-Windows.cmd -Profile "D:\Games\CurseForge\minecraft\Instances\My Cobbleverse"
Setup-Windows.cmd -InstancesRoot "D:\Games\CurseForge\minecraft\Instances"
```

`-Check` reports differences without changing the game profile. For an unusual custom location that CurseForge does not expose through its local settings, use `-InstancesRoot`. To supply the officially downloaded **1.8.1 [CF]** ZIP yourself, add `-OfficialZip "C:\Downloads\COBBLEVERSE-1.8.1-CF.zip"`.

The Windows launcher verifies the setup script and file inventory using pinned SHA-256 hashes. The PowerShell source and inventory are also available here for inspection. Cobbleverse and its content belong to their creators.
