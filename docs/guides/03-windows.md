# Windows client

The Windows client is an **x64** MSI for Windows 10 and Windows 11. It installs
the binary, `wintun.dll`, and a Windows service. There is no GUI and no
notification-tray icon: everything is driven from PowerShell.

Windows on ARM, Windows 7/8, and the x86 architecture are not supported.

## Download

From the GitHub release, take:

```text
auroranet_0.71.6_windows_amd64.msi
```

Verify `SHA256SUMS` and its GPG signature before installing when possible.

## Install

1. Double-click the MSI.
2. SmartScreen shows a warning because the MSI is **not Authenticode-signed**:
   **More info** → **Run anyway**.
3. Installation is `perMachine`: administrator rights are required.
4. The **AuroraNet** service is created with automatic startup and started
   immediately.

Installed content:

| Item | Location |
| --- | --- |
| Binary | `C:\Program Files\AuroraNet\auroranet.exe` |
| TUN driver | `C:\Program Files\AuroraNet\wintun.dll` |
| Configuration | `C:\ProgramData\AuroraNet\config.json` |
| Logs | `C:\ProgramData\AuroraNet\client.log` |
| Service | `AuroraNet` (LocalSystem, automatic startup) |

The service is started with:

```text
service run config C:\ProgramData\AuroraNet\config.json log-level info
```

## The binary is not on PATH

The MSI does not add `C:\Program Files\AuroraNet` to `PATH`. Two options:

**Option A: use the full path** in every command:

```powershell
& "C:\Program Files\AuroraNet\auroranet.exe" version
```

**Option B: add the directory to PATH** (once, as administrator):

```powershell
[Environment]::SetEnvironmentVariable(
  "Path",
  [Environment]::GetEnvironmentVariable("Path", "Machine") + ";C:\Program Files\AuroraNet",
  "Machine"
)
```

Close and reopen PowerShell. `auroranet` is then recognized.

## Join a network

Open **administrator PowerShell**:

```powershell
auroranet up `
  --management-url https://vpn.example.com `
  --setup-key <KEY>
```

Or with the full path:

```powershell
& "C:\Program Files\AuroraNet\auroranet.exe" up `
  --management-url https://vpn.example.com `
  --setup-key <KEY>
```

If `auroranet` is not recognized, PATH has not been refreshed: reopen the
terminal or use the full path.

The `--management-url` option is required as long as the compiled default
(`https://api.aurora-net.org`) does not resolve to your server.

## Verify

```powershell
auroranet status
auroranet status -d
Get-Service AuroraNet
```

Expected result: `Management: Connected`, `Signal: Connected`, and an overlay
address `100.x.y.z` for the peer.

If the service does not start:

```powershell
Get-Service AuroraNet | Format-List *
Get-EventLog -LogName Application -Source AuroraNet -Newest 20
```

Application logs are also in `C:\ProgramData\AuroraNet\client.log`.

## Manage the service

```powershell
Get-Service AuroraNet
Start-Service AuroraNet
Stop-Service AuroraNet
Restart-Service AuroraNet
```

After a Windows restart, the service starts automatically and the client
reconnects with the saved configuration. To disable this behavior, use
`--disable-auto-connect` during `up`, or `auroranet down`.

## Update

Install the MSI of the new version over the existing one: the `UpgradeCode` is
stable, so Windows performs an in-place upgrade and keeps
`C:\ProgramData\AuroraNet\config.json`.

After installation:

```powershell
auroranet version
auroranet status
```

The MSI has no built-in automatic update: download the new version from the
releases.

## Uninstall

1. **Settings → Apps → Installed apps → AuroraNet → Uninstall**.
2. The MSI stops and removes the service.
3. The `C:\ProgramData\AuroraNet` directory (configuration and logs) is not
   removed automatically. Delete it manually if needed:

```powershell
Remove-Item -Recurse -Force "C:\ProgramData\AuroraNet"
```

## Limitations and precautions

- **No GUI**: no tray icon and no graphical network installer. Use the CLI and
  the dashboard.
- **Unsigned MSI**: distribute it with its SHA-256 checksum and GPG signature;
  SmartScreen will still appear.
- **Antivirus / EDR**: some products inspect the Wintun driver. Allow
  `auroranet.exe` and the service if necessary.
- **Clock**: a skewed Windows clock breaks TLS and authentication. Enable
  automatic time synchronization.
- **Corporate networks**: a TLS-intercepting proxy can make the management
  connection fail. Add the company root certificate to the Windows store, or use
  an unfiltered network.

For configuration options, see
[Client configuration](05-client-configuration.md). On failure, see
[Troubleshooting](06-troubleshooting.md).
