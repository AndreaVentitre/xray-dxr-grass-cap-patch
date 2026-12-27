# xray-dxr-grass-cap-patch

Proof-of-concept PowerShell binary patch for **X-Ray DXR v0.1-beta** that fixes disappearing 3D grass in dense outdoor areas by raising two hardcoded instance caps.

## What It Patches

| Binary | Component | Original Limit | New Limit |
|---|---|---|---|
| `xrEngine.exe` | OGSR-Engine (grass instances) | `10,000` (`0x2710`, `0x34`-byte struct, `0x7EF40` buffer / `0x7EF67` alloc) | `1,000,000` (`0xF4240`, `0x31D6500` buffer / `0x31D6527` alloc) |
| `xrDXR.dll` | DXR renderer (TLAS instances) | `20,000` (`0x4E20`, 64 bytes per `D3D12_RAYTRACING_INSTANCE_DESC`, `0x138800` buffer) | `1,048,576` (`0x100000`, `0x4000000` / 64 MB buffer) |

## Compatibility Warning

The RVAs in `patch_dxr_limits_1m.ps1` target **X-Ray DXR v0.1-beta only**. The script validates expected original bytes before applying any patch and aborts safely on mismatches (including **v0.2-beta** or other builds). For v0.2-beta test notes and upstream tracking, refer to the issue opened on `zxcchel/X-Ray-DXR`.

## Usage

```powershell
.\patch_dxr_limits_1m.ps1 -TargetDir "path\to\bin_x64"
```

- On first run, the script automatically creates `.bak` backups of the target binaries before patching.
- On re-run, it restores the original binaries from the `.bak` backups.

## Disclaimer

This repository is provided solely as a technical proof of concept and diagnostic reference for upstream X-Ray DXR development. No game or mod binaries are distributed here.
