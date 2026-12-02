<#
    Builds the ase_llm server extension and copies it next to the built mod.

    Usage:  .\build.ps1 [-Dest <folder>]
      Dest defaults to ..\..\build\A3A-Plus (the folder buildAddons.ps1 fills). The DLL is copied
      as ase_llm_x64.dll, the name Arma 3 (64-bit) loads for "ase_llm" callExtension.

    The DLL is only needed on the dedicated server (or the listen-server host). Clients never call
    it. See docs\ase\LLM.md for the API key and BattlEye notes.
#>
param([string]$Dest = (Join-Path $PSScriptRoot "..\..\build\A3A-Plus"))

$ErrorActionPreference = "Stop"
Push-Location $PSScriptRoot
try {
    cargo test --release
    if ($LASTEXITCODE -ne 0) { throw "cargo test failed" }
    cargo build --release
    if ($LASTEXITCODE -ne 0) { throw "cargo build failed" }
} finally { Pop-Location }

New-Item -ItemType Directory -Force $Dest | Out-Null
$out = Join-Path $Dest "ase_llm_x64.dll"
Copy-Item (Join-Path $PSScriptRoot "target\release\ase_llm.dll") $out -Force
"ase_llm built: $out"
