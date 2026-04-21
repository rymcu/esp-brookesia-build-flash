# ESP-Brookesia Build Flash

Codex skill and helper scripts for building, merging, packaging, flashing, and verifying ESP-Brookesia firmware. The current workflow is focused on the `examples/agent/chatbot` project and the `rymcu_bigsmart` board.

## What Is Included

- `SKILL.md`: Codex skill instructions for the ESP-Brookesia build and flash workflow.
- `scripts/package-merged-firmware.ps1`: PowerShell automation for board config generation, build, firmware merge, package creation, and optional flashing.
- `scripts/package-merged-firmware.bat`: Windows batch wrapper for the PowerShell script.
- `references/`: Bring-up notes, expected logs, merge commands, package layout, and common failure patterns.
- `agents/openai.yaml`: Agent-facing display metadata.

## Requirements

- Windows PowerShell.
- ESP-IDF available in the current shell, or an ESP-IDF PowerShell profile / `export.ps1` path passed to the script.
- A local ESP-Brookesia checkout.
- Python and `esptool` from the ESP-IDF environment.

## Quick Start

Clone this repository:

```powershell
git clone https://github.com/rymcu/esp-brookesia-build-flash.git
cd esp-brookesia-build-flash
```

Build and package a merged firmware image:

```powershell
.\scripts\package-merged-firmware.ps1 -RepoRoot '<ESP_BROOKESIA_REPO>' -Board rymcu_bigsmart
```

If ESP-IDF is not loaded in the current shell, let the script load it:

```powershell
.\scripts\package-merged-firmware.ps1 -RepoRoot '<ESP_BROOKESIA_REPO>' -Board rymcu_bigsmart -PowerShellProfile 'C:\Espressif\tools\Microsoft.v5.5.4.PowerShell_profile.ps1'
.\scripts\package-merged-firmware.ps1 -RepoRoot '<ESP_BROOKESIA_REPO>' -Board rymcu_bigsmart -IdfPath 'C:\esp\v5.5.4\esp-idf'
```

Flash the merged image immediately after packaging:

```powershell
.\scripts\package-merged-firmware.ps1 -RepoRoot '<ESP_BROOKESIA_REPO>' -Board rymcu_bigsmart -Flash -Port '<PORT>'
```

## Outputs

The script writes package artifacts under the chatbot example build directory:

```text
<ESP_BROOKESIA_REPO>\examples\agent\chatbot\build\
  <board>_merged.bin
  packages\<board>\<timestamp>\
    <board>_merged.bin
    flash_args.txt
    flasher_args.json
    manifest.json
    README.txt
  packages\<board>\<board>_package_<timestamp>.zip
```

The merged raw image is intended to flash at offset `0x0`.

## Install As A Codex Skill

To use this repository directly as a local Codex skill:

```powershell
$skillDir = Join-Path $env:USERPROFILE '.codex\skills\esp-brookesia-build-flash'
git clone https://github.com/rymcu/esp-brookesia-build-flash.git $skillDir
```

Then ask Codex to use `$esp-brookesia-build-flash` when working in the ESP-Brookesia repository.

## Notes

- Run `idf.py gen-bmgr-config -b <board>` whenever board YAML files, board defaults, or board-specific setup code changed.
- Treat `sdkconfig` as build input. A stale `sdkconfig` can make correct code look broken.
- Prefer the packaging script over manually retyping flash offsets.
- Use a short serial capture for boot verification when you only need startup logs.
