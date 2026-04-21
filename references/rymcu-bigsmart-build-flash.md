# RYMCU BigSmart Build / Flash Notes

## Environment

- Workspace: `<ESP_BROOKESIA_REPO>`
- Example project: `<ESP_BROOKESIA_REPO>\examples\agent\chatbot`
- ESP-IDF example: `C:\esp\v5.5.4\esp-idf`
- PowerShell profile example: `C:\Espressif\tools\Microsoft.v5.5.4.PowerShell_profile.ps1`
- Flash port example: `<PORT>`

## Recommended command sequence

```powershell
$RepoRoot = '<ESP_BROOKESIA_REPO>'
cd "$RepoRoot\examples\agent\chatbot"
# Load your ESP-IDF environment first. One Windows example is:
. 'C:\Espressif\tools\Microsoft.v5.5.4.PowerShell_profile.ps1'
idf.py gen-bmgr-config -b rymcu_bigsmart
idf.py reconfigure build
idf.py -p <PORT> flash
```

## What `gen-bmgr-config` solved here

The most important lesson from this board port was that code-level fixes were already present, but the local build still used an old `sdkconfig`.

Symptoms:

- `sdkconfig.defaults.board` had the new audio route options.
- `codec_recorder_impl.cpp` had the new routed main/reference logic.
- But the final `examples/agent/chatbot/sdkconfig` still showed:

```text
# CONFIG_BROOKESIA_HAL_ADAPTOR_AUDIO_CODEC_RECORDER_ENABLE_MAIN_REFERENCE_ROUTE is not set
```

Meaning:

- The board defaults were not active in the actual local build.
- Any runtime test based on that build would give misleading results.

What fixed it:

- Run `idf.py gen-bmgr-config -b rymcu_bigsmart`
- Let the tool back up the stale `sdkconfig` to `sdkconfig.bmgr_board.old`
- Re-run `idf.py reconfigure build`

## Config values worth checking after reconfigure

In `examples/agent/chatbot/sdkconfig`, confirm:

```text
CONFIG_BROOKESIA_BOARD_CAPABILITY_BATTERY_STATUS=y
CONFIG_BROOKESIA_HAL_ADAPTOR_AUDIO_CODEC_RECORDER_ENABLE_MAIN_REFERENCE_ROUTE=y
CONFIG_BROOKESIA_HAL_ADAPTOR_AUDIO_CODEC_RECORDER_MAIN_REFERENCE_ROUTE_RAW_CHANNELS=4
CONFIG_BROOKESIA_HAL_ADAPTOR_AUDIO_CODEC_RECORDER_MAIN_REFERENCE_ROUTE_GAIN_CHANNELS=4
CONFIG_BROOKESIA_HAL_ADAPTOR_AUDIO_CODEC_RECORDER_MAIN_REFERENCE_ROUTE_MAIN_SLOT=2
CONFIG_BROOKESIA_HAL_ADAPTOR_AUDIO_CODEC_RECORDER_MAIN_REFERENCE_ROUTE_MAIN_GAIN_CHANNEL=1
CONFIG_BROOKESIA_HAL_ADAPTOR_AUDIO_CODEC_RECORDER_MAIN_REFERENCE_ROUTE_REFERENCE_SLOT=1
CONFIG_BROOKESIA_HAL_ADAPTOR_AUDIO_CODEC_RECORDER_MAIN_REFERENCE_ROUTE_REFERENCE_GAIN_CHANNEL=2
```

If these are missing, stop and fix config generation first.

## Post-build files worth checking

- `build/example_agent_chatbot.bin`
- `build/bootloader/bootloader.bin`
- `build/partition_table/partition-table.bin`
- `build/flash_args`

`flash_args` is especially useful when confirming the app offset and the extra partitions that were flashed.

## Runtime log patterns that indicated success

### Board and display

```text
Selected Board: rymcu_bigsmart
RYMCU_BIGSMART_SETUP: Creating ST7789 panel
BOARD_MANAGER: Device display_lcd initialized
```

### ES7210 and TDM input

```text
DEV_AUDIO_CODEC: ADC over I2S is enabled
ES7210: Enable ES7210_INPUT_MIC1
ES7210: Enable ES7210_INPUT_MIC2
ES7210: Enable ES7210_INPUT_MIC3
ES7210: Enable ES7210_INPUT_MIC4
ES7210: Enable TDM mode
```

### I2S RX opened with the expected format

```text
I2S_IF: TDM mode, dir: RX, data_bit: 16, slot_bit: 16, total_slot: 4, slot_mask: 0xf
```

### AFE sees the intended 2-channel routed input

```text
pcm_config.total_ch_num: 2
pcm_config.mic_num: 1: [ ch0 ]
pcm_config.ref_num: 1: [ ch1 ]
aec_init: true
```

## Fast serial capture pattern

When you only need 5 to 10 seconds of boot logs, a short pyserial capture is less disruptive than leaving `idf.py monitor` attached.

Pattern:

1. Open `<PORT>` at `115200`
2. Toggle reset if needed
3. Read for a fixed duration
4. Search for the expected init lines above

This is useful after flashing when you want proof of init state without risking a leftover monitor process holding the port.

## Common failure patterns

### 1. Build succeeds but board behavior is still old

Usually means:

- `sdkconfig` is stale
- `gen-bmgr-config` was not rerun
- runtime verification used logs from an old image

### 2. Flash fails due to port access

Usually means:

- a previous `idf.py monitor`
- another serial tool still owns `<PORT>`

Fix:

- close the monitor
- kill leftover Python monitor processes
- flash again

### 3. Code looks correct but mic still appears unconfigured

Check in order:

1. final `sdkconfig`
2. `board_manager.defaults`
3. boot log for `ES7210` init lines
4. boot log for `I2S_IF: TDM mode`
5. AFE channel summary

Do not jump straight into driver surgery until those checks fail.
