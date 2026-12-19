# PlatformIO terminal verification

Run from the repository root, not a node firmware directory:

```powershell
pio test
pio check
```

If `pio` is not on PATH, use the PlatformIO terminal in VS Code or:

```powershell
& "C:/esp32/.platformio/penv/Scripts/platformio.exe" test
& "C:/esp32/.platformio/penv/Scripts/platformio.exe" check
```

## What the commands do

The root project uses PlatformIO Native 1.2.1 and Unity. It runs on your laptop, without a COM port, upload, or hardware connection. The firmware projects in GatewayNode, RelayNode, and SensorNode remain separate.

Three Unity cases call the existing assert-based regression programs, compiling actual production code with fake GPIO/HTTP/FreeRTOS interfaces:

- native_gateway / test_gateway: stream capacity, allocation failure, state changes, heartbeat, cleanup.
- native_sensor / test_sensor: stable startup, changes, chatter rejection, retry spacing.
- native_relay / test_relay: bounded repeat burst, current-state reads, coalescing, setup failure.

The result is **3 regression cases**, not 24 PlatformIO cases. Each contains multiple assertions. The 24 JavaScript browser cases remain separate: `node --test GatewayNode/test/web_ui.test.cjs`.

Install GCC/G++ on the host. On this Windows machine the helper detects C:/msys64/ucrt64/bin; elsewhere use PATH or set HOST_TOOLCHAIN_BIN to a compiler bin directory. Unity is installed by PlatformIO on first use. Assertions are explicitly enabled with -UNDEBUG.

## Static analysis scope and findings

`pio check` analyzes the actual HTTP-server, LDR-task, and report-worker sources through small include adapters. It is not whole-firmware analysis and does not check RF delivery or hardware behavior. It uses host interface declarations and elides GNU asm aliases for parser compatibility.

The current strict run (`pio check --fail-on-defect low`) reports **No defects found** for all three configured targets. Previously, Cppcheck reported four linker-range pointer diagnostics and a const-array suggestion. Asset lengths now subtract numeric `std::uintptr_t` linker addresses rather than pointers to separately declared symbols, and the route table is const. No diagnostic exclusions for those findings are needed. Older captured logs remain historical evidence, not current results.

## Screenshot capture

Run each command separately and capture the actual terminal with its command and final summary visible. Do not crop out findings. Attach the two screenshots in chat; they can then be added to the README with truthful captions. Generated log images are not used as screenshot evidence.
