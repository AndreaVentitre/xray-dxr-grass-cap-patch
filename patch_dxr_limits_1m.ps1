param(
    [string]$TargetDir = "."
)

$ErrorActionPreference = "Stop"

$NEW_GRASS_CAP       = [uint32]1000000                     # 0xF4240
$NEW_GRASS_BYTES     = [uint32]($NEW_GRASS_CAP * 0x34)     # 0x31D6500
$NEW_GRASS_ALLOC     = [uint32]($NEW_GRASS_BYTES + 39)     # 0x31D6527

$NEW_TLAS_CAP        = [uint32]1048576                     # 0x100000 (margine sopra 1M erba + statici/alberi/dinamici)
$NEW_TLAS_BUF_BYTES  = [uint32]($NEW_TLAS_CAP * 64)      # 0x4000000 (64 MB per buffer)

function Get-RawOffsetFromRva {
    param([byte[]]$Data, [uint32]$Rva)
    $peOff   = [BitConverter]::ToUInt32($Data, 0x3C)
    $numSec  = [BitConverter]::ToUInt16($Data, $peOff + 6)
    $optSize = [BitConverter]::ToUInt16($Data, $peOff + 20)
    $secOff  = $peOff + 24 + $optSize

    for ($i = 0; $i -lt $numSec; $i++) {
        $entry = $secOff + ($i * 40)
        $vsize = [BitConverter]::ToUInt32($Data, $entry + 8)
        $vaddr = [BitConverter]::ToUInt32($Data, $entry + 12)
        $rsize = [BitConverter]::ToUInt32($Data, $entry + 16)
        $rptr  = [BitConverter]::ToUInt32($Data, $entry + 20)
        $span  = [Math]::Max($vsize, $rsize)
        if ($Rva -ge $vaddr -and $Rva -lt ($vaddr + $span)) {
            return [int]($rptr + ($Rva - $vaddr))
        }
    }
    throw ("RVA 0x{0:X} fuori dalle sezioni PE." -f $Rva)
}

function Test-ByteSequence {
    param([byte[]]$Data, [int]$Offset, [byte[]]$Expected)
    if ($Offset + $Expected.Length -gt $Data.Length) { return $false }
    for ($i = 0; $i -lt $Expected.Length; $i++) {
        if ($Data[$Offset + $i] -ne $Expected[$i]) { return $false }
    }
    return $true
}

function Restore-And-Patch {
    param(
        [string]$Path,
        [array]$Patches,
        [string]$Label
    )
    $bak = "$Path.bak"
    if (-not (Test-Path -LiteralPath $bak)) {
        if (-not (Test-Path -LiteralPath $Path)) {
            throw "Ne' il file originale ne' il backup esistono: $Path"
        }
        Copy-Item -LiteralPath $Path -Destination $bak
        Write-Host "[BACKUP] Creato $bak"
    } else {
        Write-Host "[RESTORE] Ripristino $Path da $bak"
        Copy-Item -LiteralPath $bak -Destination $Path -Force
    }

    [byte[]]$data = [System.IO.File]::ReadAllBytes($Path)

    Write-Host "Patching $Label..."
    foreach ($p in $Patches) {
        $raw = Get-RawOffsetFromRva -Data $data -Rva $p.Rva
        [byte[]]$exp = [BitConverter]::GetBytes([uint32]$p.Expected)
        [byte[]]$rep = [BitConverter]::GetBytes([uint32]$p.Replacement)

        if (-not (Test-ByteSequence -Data $data -Offset $raw -Expected $exp)) {
            $found = [BitConverter]::ToUInt32($data, $raw)
            throw ("Byte inattesi a RVA 0x{0:X} in {1}: trovato 0x{2:X}, atteso 0x{3:X}" -f $p.Rva, $Path, $found, $p.Expected)
        }

        [Array]::Copy($rep, 0, $data, $raw, 4)
        Write-Host ("  - RVA 0x{0:X}: 0x{1:X} -> 0x{2:X}" -f $p.Rva, $p.Expected, $p.Replacement)
    }

    # Azzera il checksum PE nell'Optional Header
    $peOff = [BitConverter]::ToUInt32($data, 0x3C)
    [byte[]]$zero = [BitConverter]::GetBytes([uint32]0)
    [Array]::Copy($zero, 0, $data, $peOff + 24 + 64, 4)

    [System.IO.File]::WriteAllBytes($Path, $data)
    Write-Host "[OK] Salvato $Path"
}

$exePath = Join-Path $TargetDir "xrEngine.exe"
$dllPath = Join-Path $TargetDir "xrDXR.dll"

$exePatches = @(
    @{ Rva = [uint32](0x2764B7 + 2); Expected = [uint32]10000;   Replacement = $NEW_GRASS_CAP },
    @{ Rva = [uint32](0x27D440 + 2); Expected = [uint32]10000;   Replacement = $NEW_GRASS_CAP },
    @{ Rva = [uint32](0x27DE99 + 2); Expected = [uint32]10000;   Replacement = $NEW_GRASS_CAP },
    @{ Rva = [uint32](0x27DEDD + 1); Expected = [uint32]0x7EF67; Replacement = $NEW_GRASS_ALLOC },
    @{ Rva = [uint32](0x27DF87 + 3); Expected = [uint32]0x7EF40; Replacement = $NEW_GRASS_BYTES },
    @{ Rva = [uint32](0x27DFC2 + 1); Expected = [uint32]0x7EF67; Replacement = $NEW_GRASS_ALLOC }
)

$dllPatches = @(
    @{ Rva = [uint32](0x3D689 + 1); Expected = [uint32]0x138800; Replacement = $NEW_TLAS_BUF_BYTES },
    @{ Rva = [uint32](0x3D6D4 + 1); Expected = [uint32]0x138800; Replacement = $NEW_TLAS_BUF_BYTES },
    @{ Rva = [uint32](0x40F14 + 1); Expected = [uint32]0x4E20;   Replacement = $NEW_TLAS_CAP },
    @{ Rva = [uint32](0x41000 + 3); Expected = [uint32]0x4E20;   Replacement = $NEW_TLAS_CAP },
    @{ Rva = [uint32](0x41557 + 3); Expected = [uint32]0x4E20;   Replacement = $NEW_TLAS_CAP }
)

Restore-And-Patch -Path $exePath -Patches $exePatches -Label "xrEngine.exe (1.000.000 istanze erba)"
Restore-And-Patch -Path $dllPath -Patches $dllPatches -Label "xrDXR.dll (1.048.576 istanze TLAS)"

Write-Host "`nFatto. Riavvia il gioco e controlla l'overlay Home."
