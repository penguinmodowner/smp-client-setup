# SMP client setup for Windows

This tool prepares a CurseForge client to join our Minecraft Java 1.21.1 SMP. It uses Fabric 0.19.5 and the official Cobbleverse **1.8.1 [CF]** release.

## Install

1. In CurseForge, install **Cobbleverse 1.8.1 [CF]** into its own profile. A friend who already imported our 1.8.1 profile can repair that copy. [Official pack and exact release](https://www.curseforge.com/minecraft/modpacks/cobbleverse-cobblemon/files/9916857)
2. On this GitHub page choose **Code → Download ZIP**. Extract the ZIP into its own folder, outside the Minecraft profile. Close Minecraft.
3. Double-click **Setup-Windows.cmd**. Press Enter if the displayed CurseForge profile is the correct one. Otherwise, in CurseForge use the profile menu **⋮ → Open Folder**, copy the folder path from Explorer, and paste it at the prompt.
4. When the tool reports success, launch that profile in CurseForge. Open **Multiplayer → Add Server** and use the address from the server owner.

The tool installs the 14 add-ons used by the host, including Essential, TM Case, and the ore and tree vein miners. It also restores bundled dependencies such as **TM Craft 1.4.19+1.8.4**, which a shared CurseForge export may omit. Downloads come from CurseForge's file servers. Restoring a missing bundled file can require the full official archive (about 236 MB).

## Check an existing installation

Open PowerShell in the extracted tool folder and run:

```powershell
.\Sync-Mods.ps1 -Check -Profile 'C:\path\to\your CurseForge profile'
```

The check verifies the 151 active mod jars, the disabled Terralith jar, and pinned data and resource packs by SHA-256. It checks that the pack's shipped settings, licenses, and shader files exist. Existing settings are preserved. Additional active mod jars are listed for review. A repair saves originals of mismatched archives under `smp-setup-backups` in the profile.

If a bundled file download fails, manually download the ZIP from the official release above, then run:

```powershell
.\Sync-Mods.ps1 -Profile 'C:\path\to\your CurseForge profile' -OfficialZip 'C:\Downloads\COBBLEVERSE-1.8.1-CF.zip'
```

If Windows blocks a downloaded script, inspect the files first. On a personal PC, the downloaded ZIP's **Properties → Unblock** option, when available, lets you extract a trusted copy again. A managed PC may require its administrator's approval.

This community setup tool contains an installer and a file inventory. Cobbleverse and the individual mods and assets belong to their respective creators.
