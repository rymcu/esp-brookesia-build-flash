# RYMCU BigSmart Merged Package Notes

## Scope

This note documents the merged-firmware packaging flow used for `rymcu_bigsmart` in:

- repo: `<ESP_BROOKESIA_REPO>`
- project: `<ESP_BROOKESIA_REPO>\examples\agent\chatbot`
- target: `esp32s3`
- flash size: `16MB`

## Files merged for the chatbot example

From `build/flash_args`:

```text
0x0 bootloader/bootloader.bin
0x8000 partition_table/partition-table.bin
0x10000 srmodels/srmodels.bin
0xb0000 example_agent_chatbot.bin
0x82d000 spiffs_data.bin
0x8aa000 anim_icon.bin
```

The merged raw image should flash at offset `0x0`.

## Recommended merge command

After a successful build, run the merge inside the build directory with an absolute output path:

```powershell
$RepoRoot = '<ESP_BROOKESIA_REPO>'
cd "$RepoRoot\examples\agent\chatbot\build"
python -m esptool --chip esp32s3 merge_bin -o "$RepoRoot\examples\agent\chatbot\build\rymcu_bigsmart_merged.bin" -f raw --fill-flash-size 16MB @flash_args
```

Why this form is preferred:

- it reuses the exact offsets from `flash_args`
- it avoids retyping partition offsets by hand
- it avoids the relative output path pitfall seen with `idf.py merge-bin`

## Known `idf.py merge-bin` pitfall

`idf.py merge-bin` can fail if `-o` is given as a relative path such as `build\xxx.bin`.

Observed symptom:

```text
FileNotFoundError: [Errno 2] No such file or directory: 'build\\test_merged.bin'
```

Safe fixes:

- use an absolute output path
- or call `python -m esptool ... merge_bin @flash_args` directly from the build directory

## One-click script outputs

The bundled skill script writes:

- stable merged image:
  - `examples/agent/chatbot/build/rymcu_bigsmart_merged.bin`
- timestamped package directory:
  - `examples/agent/chatbot/build/packages/rymcu_bigsmart/<timestamp>/`
- package zip:
  - `examples/agent/chatbot/build/packages/rymcu_bigsmart/rymcu_bigsmart_package_<timestamp>.zip`

Each timestamped package contains:

- merged bin
- `manifest.json`
- `flasher_args.json`
- `flash_args.txt`
- `README.txt`

## Direct flash command for the merged image

```powershell
python -m esptool --chip esp32s3 -p <PORT> -b 460800 --before default_reset --after hard_reset write_flash 0x0 <ESP_BROOKESIA_REPO>\examples\agent\chatbot\build\rymcu_bigsmart_merged.bin
```

## Recommended packaging flow

The preferred entrypoint is the bundled skill script:

```powershell
& '<THIS_REPO>\scripts\package-merged-firmware.ps1' -RepoRoot '<ESP_BROOKESIA_REPO>' -Board rymcu_bigsmart
```

This packaging command already performs the merge and emits the handoff package. In this repo, "package firmware" should normally be interpreted as "produce the merged package outputs," not as "package first, then merge in a separate step."

If you are already inside the repo, start from the example directory and let the script auto-detect the repo root:

```powershell
$RepoRoot = '<ESP_BROOKESIA_REPO>'
cd "$RepoRoot\examples\agent\chatbot"
& '<THIS_REPO>\scripts\package-merged-firmware.ps1' -Board rymcu_bigsmart
```

On Windows, if you want the script to load the environment itself, pass one of:

```powershell
& '<THIS_REPO>\scripts\package-merged-firmware.ps1' -Board rymcu_bigsmart -PowerShellProfile 'C:\Espressif\tools\Microsoft.v5.5.4.PowerShell_profile.ps1'
& '<THIS_REPO>\scripts\package-merged-firmware.ps1' -Board rymcu_bigsmart -IdfPath 'C:\esp\v5.5.4\esp-idf'
```

Optional direct flash after packaging:

```powershell
$RepoRoot = '<ESP_BROOKESIA_REPO>'
cd "$RepoRoot\examples\agent\chatbot"
& '<THIS_REPO>\scripts\package-merged-firmware.ps1' -Board rymcu_bigsmart -Flash -Port <PORT>
```
