<div align="center">

![ESP32 Smart Home : Three nodes. One connected home.](docs/assets/readme-banner.png)

# ESP32 Smart Home

BCA152 Lab 2 · Local relay control and light automation over Bluetooth Mesh

[![ESP32 classic](docs/assets/badges/esp32.svg)](RelayNode) [![ESP32-S3 Gateway](docs/assets/badges/esp32-s3.svg)](GatewayNode) [![ESP-IDF 6.1](docs/assets/badges/esp-idf.svg)](GatewayNode/platformio.ini) [![PlatformIO build](docs/assets/badges/platformio.svg)](#getting-started)

[![Bluetooth Mesh](docs/assets/badges/ble-mesh.svg)](#system-architecture) [![Wi-Fi 2.4 GHz](docs/assets/badges/wifi.svg)](#getting-started) [![C and C++ firmware](docs/assets/badges/firmware.svg)](#system-architecture) [![HTML CSS JavaScript dashboard](docs/assets/badges/web.svg)](GatewayNode/web)

[![Recorded builds: 3 passed](docs/assets/badges/builds.svg)](#unit-testing) [![Recorded browser tests: 24 passed](docs/assets/badges/browser-tests.svg)](#unit-testing) [![Recorded native checks: 3 passed](docs/assets/badges/native-checks.svg)](#unit-testing) [![Core hardware verified](docs/assets/badges/hardware.svg)](#hardware-test-record)

[Overview](#project-overview) · [Architecture](#system-architecture) · [Hardware](#hardware--simulated-components) · [Setup](#getting-started) · [Tests](#unit-testing) · [Analysis](#static-code-analysis)

</div>

> The badges reflect the October integration tests at `df71770`. The December PlatformIO results appear in [Unit Testing](#unit-testing) and [Static Code Analysis](#static-code-analysis).

## Project Overview

A light sensor turns a relay on in the dark and off in bright light. You can also switch it from a dashboard on your local network. SensorNode and RelayNode run on classic ESP32 boards. An ESP32-S3 runs GatewayNode and connects the dashboard to the Bluetooth Mesh network.

## Features

| Capability | What it does |
| --- | --- |
| Local web control | Send ON and OFF commands without navigating away from the dashboard. |
| Light automation | Darkness commands ON; brightness commands OFF when the LDR crosses its threshold. |
| Live relay feedback | Update the reported-state label from RelayNode responses, including sensor-driven changes. |
| Responsive controls | Preview the latest click with a Pending label; keep only the latest unsent intent during rapid clicks. |
| Monochrome dashboard | Light and dark themes, a glass-style layout, Inter typography, and Lucide SVG icons. |
| Saved Mesh membership | Restore provisioned settings after normal firmware uploads and power cycles. |
| Node identification | Light the selected node's external attention LED through Mesh attention events. |

## Learning Objectives

- Integrate three embedded nodes using Bluetooth Mesh and a Wi-Fi gateway.
- Design periodic and event-driven FreeRTOS tasks with bounded work and memory use.
- Apply GPIO input filtering, active-low output control, and safe OFF initialization.
- Distinguish command acceptance, a reported output state, and physical load verification.
- Handle shared state, stale responses, retries, and changing browser requests.
- Verify behavior with unit/regression tests, static analysis, builds, and hardware checks.
- Maintain reproducible documentation, meaningful commits, and review branches.

<a id="architecture"></a>

## System Architecture

```mermaid
flowchart LR
    S["SensorNode<br/>Classic ESP32 · LDR input"]
    R["RelayNode<br/>Classic ESP32 · Relay output"]
    G["GatewayNode<br/>ESP32-S3 · Web + Mesh bridge"]
    B["Web browser<br/>Laptop or phone"]
    S -->|"Light-state publication · BLE Mesh"| R
    G -->|"ON / OFF command · BLE Mesh"| R
    R -->|"Reported state · BLE Mesh"| G
    B -->|"Web command · Local HTTP"| G
    G -->|"Page and live state events · Local Wi-Fi"| B
    classDef sensor fill:#191919,stroke:#b5b5b5,color:#f5f5f5
    classDef relay fill:#191919,stroke:#b5b5b5,color:#f5f5f5
    classDef gateway fill:#191919,stroke:#b5b5b5,color:#f5f5f5
    classDef browser fill:#191919,stroke:#b5b5b5,color:#f5f5f5
    linkStyle default stroke:#888888
    class S sensor
    class R relay
    class G gateway
    class B browser
```

*Figure 1. SensorNode and the Gateway both send commands to RelayNode. The Gateway serves the dashboard over local Wi-Fi.*

Use nRF Mesh to provision and configure the boards. After setup, the boards exchange Mesh messages directly. The Gateway serves the dashboard and its assets locally.

RelayNode reports the commanded state immediately and sends two repeats 150 ms apart. Each repeat reads the latest state, and a new change restarts the burst. The Gateway also queries RelayNode every two seconds. In the browser, `/events` streams the state and `/status` provides the polling fallback. Up to two pages can stream at once.

### Commands and feedback

```mermaid
sequenceDiagram
    participant S as SensorNode
    participant R as RelayNode
    participant G as GatewayNode
    participant B as Browser
    alt Stable light change
        S->>R: Mesh Generic OnOff Status
    else Manual control
        B->>G: HTTP POST /on or /off
        G->>R: Mesh Generic OnOff Set Unacknowledged
        G-->>B: Request accepted for sending
    end
    Note over R: Apply the active-low GPIO output
    R-->>G: Mesh Generic OnOff Status
    G-->>B: SSE /events updates the display
    opt Stream unavailable
        B->>G: GET /status
        G-->>B: Cached state or unknown
    end
```

*Figure 2. The browser tracks the HTTP request separately from RelayNode's state report.*

### Mesh configuration

These are addresses assigned by the phone for this tested setup, not universal defaults.

| Node | Primary address | Application models |
| --- | --- | --- |
| GatewayNode | `0x0008` | Generic OnOff Client |
| RelayNode | `0x0009` | Generic OnOff Server and Client |
| SensorNode | `0x0007` | Generic OnOff Server |

All nodes also include Configuration and Health servers. Bind the Lights AppKey to the Gateway client, both Relay OnOff models, and the Sensor OnOff server. The tested network uses NetKey index `0` and AppKey index `0`.

Configure the Sensor OnOff Server publication destination as `0x0009`, with its publication period disabled. The tested setup uses one publication retransmission at 100 ms. The firmware publishes on startup and stable light changes.

Peer constants live in [Common/BLE/lab_mesh_addresses.h](Common/BLE/lab_mesh_addresses.h). If a node is reset and reprovisioned with another address, update the peer constants and the phone's publication destination, then rebuild the affected nodes. Normal uploads do not require reprovisioning.

## FreeRTOS Architecture

Each board has its own FreeRTOS scheduler. Bluetooth callbacks receive Mesh messages, and application tasks handle sampling, status queries, reporting, and web streams. ESP-IDF manages the internal Bluetooth, Wi-Fi, event loop, and HTTP server tasks.

```mermaid
flowchart TD
    subgraph SensorNode
        L["LDR Module · sample every 50 ms"]
    end
    subgraph RelayNode
        R["Mesh callbacks · apply GPIO"]
        N["relay_reports · two repeats"]
        R -->|"Task notification"| N
    end
    subgraph GatewayNode
        Q["relay_status · query every 2 s"]
        C["Mesh callback · accept relay report"]
        G["Protected state and timestamp"]
        H["HTTP /status"]
        E["relay_events · check every 100 ms"]
        C --> G
        G --> H
        G --> E
    end
    L -->|"Mesh publication"| R
    Q -->|"Mesh GET"| R
    R -->|"Immediate or query status"| C
    N -->|"Repeated status"| C
    H -->|"Polling"| B["Browser"]
    E -->|"SSE"| B
```

*Figure 3. The relay callback wakes the repeat worker. Gateway HTTP readers use the state and timestamp written by the Mesh callback.*

The application workers block between runs with FreeRTOS delay or notification APIs. Startup checks task creation for sensing, relay reports, and Gateway queries. The HTTP handler returns an error if it cannot start an event worker. The provisioning reset helper currently leaves task creation unchecked.

## Hardware / Simulated Components

| Quantity | Component | Role |
| --- | --- | --- |
| 1 | ESP32-S3 development board, N16R8 | Gateway; Wi-Fi website and Mesh client |
| 2 | Classic ESP32 development boards | Relay and Sensor nodes |
| 1 | LDR comparator module with digital output | Light/dark threshold detection |
| 1 | Two-channel relay module | Channel 1 is used for the lab output |
| 3 | External LEDs with 220 Ω series resistors | Mesh attention / Identify indicators |
| As needed | USB data cables, jumper wires, and breadboards | Power, programming, and connections |

The lab runs on physical boards. The host tests substitute GPIO, HTTP, time, and FreeRTOS interfaces so the regression code can run on a computer. The wiring diagram below represents the physical setup.

## Pin Configuration

```mermaid
flowchart TD
    subgraph SensorNode
        S3["3V3"] -->|"VCC"| LDR["LDR module"]
        SG["GND"] ---|"GND"| LDR
        LDR -->|"DO"| S27["GPIO27"]
        S26["GPIO26"] --> SR["220 Ω"] --> SL["Identify LED"] --> SG
    end
    subgraph RelayNode
        R27["GPIO27"] -->|"IN1"| RM["Relay module · channel 1"]
        RG["GND"] ---|"Control ground"| RM
        R26["GPIO26"] --> RR["220 Ω"] --> RL["Identify LED"] --> RG
    end
    subgraph GatewayNode
        G4["GPIO4"] --> GR["220 Ω"] --> GL["Identify LED"] --> GG["GND"]
    end
```

*Figure 4. GPIO wiring for the three boards. LED anodes face the series resistors. Use the relay module's specified supply.*

| Node | Signal | Connection / behavior |
| --- | --- | --- |
| Gateway | Attention LED | GPIO4 → 220 Ω resistor → LED anode; cathode → GND |
| Relay | Attention LED | GPIO26 → 220 Ω resistor → LED anode; cathode → GND |
| Relay | Relay module IN1 | GPIO27; active LOW: LOW = ON, HIGH = OFF |
| Sensor | Attention LED | GPIO26 → 220 Ω resistor → LED anode; cathode → GND |
| Sensor | LDR digital output | DO → GPIO27; module VCC → 3V3; GND → GND |

Use the relay module's specified supply and a common ground with its controller. Keep the low-voltage control setup separate from any load wiring. The recorded functional checks do not establish mains-load switching performance.

Adjust the LDR module's potentiometer until its digital output switches reliably between the intended bright and covered conditions. The module's indicator LED is separate from the Mesh attention LED. The code uses the **digital threshold output**, not an analog lux measurement.

## Task Design

ESP-IDF's task stack-size argument is in bytes. Values below are from the source; no worst-case stack high-water measurements are claimed.

| Board / task | Priority | Stack bytes | Activation and responsibility |
| --- | --- | --- | --- |
| Sensor / `LDR Module` | 5 | 2048 | `xTaskDelayUntil`, every 50 ms; four matching samples; initial/change-only publication; failed-send retry at least 500 ms apart |
| Relay / `relay_reports` | 5 | 3072 | Blocks on task notification; two current-state repeats 150 ms apart; new notifications restart the burst |
| Gateway / `relay_status` | 5 | 3072 | Two-second delay loop; Generic OnOff Get with 1500 ms timeout when provisioned/key-bound |
| Gateway / `relay_events` | 5 | 4096 each | At most two workers; inspect cache every 100 ms; change events or two-second heartbeat; release request/socket/slot on disconnect |
| Any node / `Reboot Device` | 1 | 2048 | Created after provisioning reset; delay five seconds then restart |

`app_main` starts the services and tasks, then returns. Application workers run at priority 5 and block between jobs. The reset helper runs at priority 1 because it only waits and restarts the board.

`xTaskDelayUntil` advances the LDR wake time by 50 ms on each cycle. That keeps the schedule from drifting with each sample's processing time. A delayed task is Blocked, becomes Ready when its wait ends, and is Running when the scheduler chooses it. Stream workers delete themselves after releasing their resources.

## Inter-Task Communication

| Mechanism | Producer / consumer | Why it is used |
| --- | --- | --- |
| FreeRTOS task notification | Relay Mesh callback -> `relay_reports` | Wake one worker; coalesce newer changes instead of queuing stale states |
| Counting semaphore (capacity 2) | HTTP `/events` handler / stream workers | Bound concurrent streams and their memory/socket use |
| `portMUX_TYPE` critical section | Gateway Mesh callback / HTTP and stream readers | Read/write relay state and report timestamp together |
| C/C++ atomic boolean | Sensor stable cache; Relay output cache | Safely share a simple current value |
| Bluetooth Mesh messages | Independent boards | Carry sensor publications, commands, queries, and reports |
| SSE and HTTP | Gateway / browser | Stream reported state; POST commands; poll `/status` on stream failure |

No application FreeRTOS message queue or event group is used. Wi-Fi callbacks use the ESP-IDF event loop. A task notification does not store a sequence of relay states; repeats read the newest state.

## State Machine

The diagram describes the relay states implemented by the firmware variables and Mesh callbacks.

```mermaid
stateDiagram-v2
    [*] --> RelayOFF: relay boot
    RelayOFF --> RelayON: web ON or stable dark
    RelayON --> RelayOFF: web OFF or stable bright
    RelayON --> RelayON: ON command
    RelayOFF --> RelayOFF: OFF command
```

*Figure 5. RelayNode starts OFF. A web request or a stable light change can switch the output.*

### Control transitions

The last applied command controls the relay. A web command remains in effect while light stays in the same stable state. The sensor publishes its initial stable reading after startup, then publishes only when the light state changes.

| Action | Expected relay behavior |
| --- | --- |
| Press **Turn on** | ON |
| Press **Turn off** | OFF |
| Change from bright to dark | ON |
| Change from dark to bright | OFF |
| Leave light unchanged after a web command | Keep the web-commanded state |
| Restart RelayNode | Initialize its output to OFF |
| Restart SensorNode | Its initial stable reading can update the relay |

For example: keep the LDR bright, turn the relay ON from the website, then cover it. The relay stays ON. Uncover it into bright light and it turns OFF.

### Browser state and request history

`Checking` becomes reported ON/OFF after a fresh relay response, or `State unavailable` without fresh confirmation. Clicking previews the latest intent as Pending; the reported heading remains truthful. A matching report clears the preview, otherwise it expires back to the latest report. `Last command from this page` records only accepted website requests, not sensor activity; a page refresh clears that session history. ON state with a previous OFF website command is valid when the sensor subsequently turned it ON.

| Mechanism | Implemented behavior |
| --- | --- |
| LDR sampling | Every 50 ms; four matching samples, approximately 150–200 ms of stability |
| Sensor publication retry | Failed attempts spaced by at least 500 ms |
| Sensor retransmission filtering | Relay ignores identical sensor publications received within one second |
| Relay feedback | Immediate status plus two repeats spaced 150 ms apart; repeats use current state |
| Gateway recovery query | Every two seconds, with a 1.5-second message timeout |
| Gateway report freshness | State becomes unavailable after six seconds without a fresh report |
| Web stream | Checks cached state every 100 ms; two-second heartbeat; maximum two streams |
| Browser recovery | Five-second stream silence detection and polling fallback |

These are configured intervals, not an end-to-end latency guarantee. **State unavailable means no fresh confirmation; it does not mean the relay is OFF.**

### Protocol and startup details

The Gateway uses Generic OnOff Set Unacknowledged for web commands and Generic OnOff Get for periodic verification. RelayNode's OnOff Server handles web commands and answers state queries. Its OnOff Client receives SensorNode's OnOff Status publications. Relay feedback is also sent as OnOff Status to the Gateway.

| Input / output | Logical value | Physical or application meaning |
| --- | --- | --- |
| LDR DO | HIGH (`1`) in the calibrated tested setup | Dark; publish ON |
| LDR DO | LOW (`0`) in the calibrated tested setup | Bright; publish OFF |
| Relay IN1 | LOW (`0`) | Active-low relay output ON |
| Relay IN1 | HIGH (`1`) | Relay output OFF |

Light/dark polarity is verified behavior for the module and calibration used here. If another module behaves differently, verify its DO level before changing firmware logic. LDR logic HIGH is not wired directly to relay IN1: the sensor publishes an application state, and RelayNode applies the active-low mapping.

Relay startup prepares IN1 HIGH, configures the output, restores Mesh membership, and initializes the commanded-state cache to OFF. The Sensor stabilizes its first reading before publishing. The Gateway restores Mesh membership, joins Wi-Fi, obtains an IP address, then starts its web server. Provisioning is enabled for boards that do not already have saved membership.

### HTTP endpoints

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/` | Embedded dashboard HTML |
| GET | `/app.js` | Local browser logic |
| GET | `/inter-latin.woff2` | Self-hosted Inter font for the Gateway website |
| GET | `/licenses.txt` | Dashboard font and icon notices |
| POST | `/on` | Request relay ON over Mesh |
| POST | `/off` | Request relay OFF over Mesh |
| GET | `/status` | JSON: `{"state":"on"}`, `{"state":"off"}`, or `{"state":"unknown"}` |
| GET | `/events` | Server-sent events carrying the same state object |

The dashboard sends command requests with `X-Requested-With: fetch`. A successful response means the Gateway accepted the Mesh send request; it is not relay confirmation. A Mesh setup/key error returns HTTP 503. Ordinary form submissions redirect back to `/`.

| Visible state | Meaning |
| --- | --- |
| Checking relay | The page is waiting for its first usable report. |
| Pending | The button/glow previews the latest request while confirmation is outstanding. |
| Relay is ON / OFF | The Gateway has a fresh response from RelayNode. |
| State unavailable | There is no fresh relay report; the output is not assumed OFF. |
| Request sent | The Gateway accepted the command for sending, independently of reported state. |

The browser serializes outgoing POSTs, replaces older unsent clicks with the latest intent, and ignores superseded HTTP responses. A pending preview settles when the requested state is reported or expires back to the latest reported state. Sensor messages continue to control the relay when a new stable light state occurs.

## Repository Structure

```text
ESP32_Smart_Home/
+-- Common/
|   +-- BLE/                  Shared Mesh helpers and peer addresses
|   +-- LED/                  Shared attention LED component
+-- GatewayNode/
|   +-- include/              Headers and local, ignored secrets.h
|   +-- src/                  Mesh client, Wi-Fi, HTTP server, startup
|   +-- web/                  HTML, JavaScript, Inter font, icon licenses
|   +-- test/                 Browser and native stream checks
+-- RelayNode/
|   +-- include/
|   +-- src/                  Relay control, sensor reception, state reports
|   +-- test/                 Native state-report worker check
+-- SensorNode/
|   +-- include/
|   +-- src/                  LDR sampling and Mesh publication
|   +-- test/                 Native LDR task check
+-- platformio.ini            Host test and static analysis environments
+-- verification/             Unity entry points and Cppcheck adapters
+-- tools/                    Additional verification commands
+-- docs/
    +-- assets/               Approved silver-house banner, monochrome logo badges, icons, and credits
    +-- LIVE_STATE_TEST.md    Setup notes and hardware acceptance checklist
```

The [December 16 evidence](docs/evidence/2026-12-16/README.md) contains the terminal screenshots. The [December 13 record](docs/evidence/2026-12-13/README.md) contains the earlier logs.

### Development record

The project grew through relay control and initial Gateway work, LDR sensor
integration, then combined testing of web control, sensor commands, and live
state feedback. The final integration is available on **`main`**.

Integration commit: **`df71770`**. Merge into `main`: **`326a654`**.
Use the repository's Git history for the implementation record and
[GitHub's contributor history](https://github.com/REGINE-BERMUDO/ESP32_Smart_Home/graphs/contributors)
for authorship. Earlier feature branches preserve development versions.

The [requirements mapping](docs/README_REQUIREMENTS.md) records how the lab's documentation and evidence fit the assignment template.

<a id="setup"></a>

## Getting Started

### Open the repository

```powershell
git clone https://github.com/REGINE-BERMUDO/ESP32_Smart_Home.git
cd ESP32_Smart_Home
```

Keep `Common`, `GatewayNode`, `RelayNode`, and `SensorNode` together. Each node has its own `platformio.ini` and shares components from `Common`.

Use VS Code with PlatformIO. Select the node's folder as the PlatformIO project when building or uploading. The tested firmware uses the ESP-IDF framework; the project configuration uses the `espressif32` platform without a pinned platform version.

### Configure Gateway Wi-Fi

Create **`GatewayNode/include/secrets.h`** locally:

```c
// Local configuration: do not commit real credentials.
#define WIFI_SSID "YOUR_2_4_GHZ_WIFI_NAME"
#define WIFI_PASSWORD "YOUR_WIFI_PASSWORD"
```

Use a 2.4 GHz access point. The tested arrangement used a laptop's 2.4 GHz mobile hotspot while its upstream Wi-Fi connection used 5 GHz. The browser must have a network route to the Gateway.

`secrets.h` is Git-ignored. Verify before sharing:

```powershell
git check-ignore GatewayNode/include/secrets.h
```

### Provisioning and dashboard access

For a new, unprovisioned board, use the nRF Mesh phone app to add the node, optionally Identify it, provision it, add the AppKey, and bind/configure the application models listed above. Keep the nodes in the same Mesh network.

For an already provisioned board, leave its saved membership in place. Its log should show a restored Mesh address. Deleting an entry only in the phone does not necessarily erase the node's saved provisioning state.

### Open the dashboard

Read the Gateway serial log:

```text
gateway_wifi: Gateway IP: <assigned-address>
gateway_web: Web server started
```

Open **`http://<assigned-address>`** from your laptop or phone. Use the latest printed address; DHCP can change it. After uploading changed web assets, refresh with **Ctrl+F5** on desktop or reload the page on mobile.

The HTML, JavaScript, Inter font, and SVG icons are embedded in Gateway firmware. A separate frontend server or React build is not required.

## Building the Project

From the repository root, using a terminal where `pio` is available:

```powershell
pio run -d RelayNode
pio run -d SensorNode
pio run -d GatewayNode
```

Find the connected board's port:

```powershell
pio device list
```

Example upload and monitor for the Gateway:

```powershell
pio run -d GatewayNode -t upload --upload-port COM10
pio device monitor --port COM10 --baud 115200
```

Replace `GatewayNode` and the port for the board being programmed. The Gateway configuration currently names `COM10` and the Sensor configuration names `COM3`; these are local machine settings. Always identify the connected board rather than assuming the port. Close a serial monitor before uploading through the same port.

The October integration record covers builds of all three nodes. The December build folder contains a successful Gateway build and incomplete RelayNode and SensorNode reruns. The December 16 terminal screenshots below cover the host checks. [Build and test logs](docs/evidence/2026-12-13/README.md)

<a id="verification"></a>

## Unit Testing

Run this from the repository root with PlatformIO and a host GCC/G++ toolchain:

```powershell
pio test
```

The root PlatformIO project runs three Unity regression cases on the computer. Each case compiles the relevant production code with substitutes for hardware or transport interfaces. [Host setup and case details](verification/README.md)

![PlatformIO terminal showing all three native regression cases passing](docs/evidence/2026-12-16/pio-unit-tests.png)

*December 16 terminal capture. Gateway, Sensor, and Relay each passed, for a total of three cases and zero failures.*

| Case | Coverage |
| --- | --- |
| Gateway HTTP stream | Stream capacity, allocation failures, state changes, heartbeat, and cleanup |
| Sensor LDR task | Stable startup, threshold chatter, change-only publication, and retry spacing |
| Relay report worker | Two repeats, latest-state reads, coalescing, and startup failure |

The separate Node.js suite recorded 24 passes. It covers command ordering, pending previews, live reports, stale responses, timeouts, and themes.

<details>
<summary><strong>Run the regression checks</strong></summary>

Browser logic requires Node.js:

```powershell
node --test GatewayNode/test/web_ui.test.cjs
```

Native checks require a host GCC/G++ compiler, separately from the ESP32 toolchain. From the repository root:

```powershell
g++ -std=c++17 -Wall -Wextra -Wno-unused-variable -I GatewayNode/test/host/include GatewayNode/test/host/test_stream.cpp -o "$env:TEMP/stream-test.exe"
& "$env:TEMP/stream-test.exe"

gcc -std=c11 -Wall -Wextra -Wno-unused-parameter -I SensorNode/test/host/include SensorNode/test/host/test_ldr.c -o "$env:TEMP/ldr-test.exe"
& "$env:TEMP/ldr-test.exe"

g++ -std=c++17 -Wall -Wextra -I RelayNode/test/host/include -I RelayNode/include RelayNode/test/host/test_state_reporter.cpp -o "$env:TEMP/state-report-test.exe"
& "$env:TEMP/state-report-test.exe"
```

Detailed test notes: [Gateway](GatewayNode/test/README.md) · [Sensor](SensorNode/test/README.md) · [Relay](RelayNode/test/README.md).

</details>

## Static Code Analysis

Run this from the repository root:

```powershell
pio check --fail-on-defect low
```

PlatformIO runs Cppcheck on the HTTP server, LDR task, and relay report worker through their host adapters. These three targets cover selected production code. ESP-IDF internals and the full radio and Wi-Fi paths fall outside that scope.

![PlatformIO terminal reporting no defects found in Gateway, Sensor, and Relay](docs/evidence/2026-12-16/pio-static-analysis.png)

*December 16 terminal capture. All three configured analysis targets completed with “No defects found.”*

| Earlier finding | Resolution |
| --- | --- |
| Four pointer subtraction reports for embedded asset lengths | The HTTP handlers now subtract numeric linker addresses as `std::uintptr_t`. |
| Route array could be constant | The route table now uses `const`. |
| Five unused-function reports in an earlier Gateway-only scan | The functions have callers in other source files. The older analyzer run did not resolve those calls. |

The current check needs no exclusions for the pointer or route findings. The earlier analysis and its tool-specific exclusions are recorded in the [December 13 logs](docs/evidence/2026-12-13/README.md).

<a id="hardware-test-record"></a>

## Functional Verification

The table records observations from the October hardware session. The video below shows the dashboard and hardware in operation.

| Test | Expected behavior | Recorded outcome |
| --- | --- | --- |
| Web ON | Relay ON; reported state and glow settle to ON | Passed |
| Web OFF | Relay OFF; reported state and glow settle to OFF | Passed |
| Cover LDR from bright | Darkness commands ON | Passed |
| Uncover LDR into bright light | Brightness commands OFF | Passed |
| Combined web + sensor control | Web ON while bright; covering keeps ON; uncovering turns OFF | Passed |
| Node Identify / attention | Selected node's external attention LED lights | Reported working during setup |
| Perceived confirmation delay | State feedback follows relay operation promptly | Operator reported much smaller delay after report retries; no fixed latency guarantee |

**Recovery and endurance checks to record:** relay disconnect/reconnect, Wi-Fi interruption/recovery, multiple open pages, repeated reloads, and extended operation. These are acceptance scenarios, not completed-test claims. Follow the [full hardware checklist](docs/LIVE_STATE_TEST.md) and add the actual outcome and evidence after each test.

The December verification focused on the host tests and static analysis.

<a id="demo-and-records"></a>

### Lab 2 video demonstration

<table align="center">
<tr>
<td align="center">

https://github.com/user-attachments/assets/b0bd2d7d-5d78-4c6f-8fdb-e7f501caadd9

</td>
</tr>
</table>

### Evidence records

| Record | What to capture | Status |
| --- | --- | --- |
| Complete setup | All three boards and their low-voltage connections | Photo to add |
| Node wiring | Gateway LED, relay IN1/LED, and LDR DO/LED connections | Photos to add |
| Dashboard | Light/dark themes and confirmed ON/OFF states | Screenshots to add |
| Provisioning | Node list, model bindings, and sensor publication destination | Screenshots to add; redact Mesh keys |
| Functional demo | Web ON/OFF followed by covered/uncovered LDR behavior | [Watch the recording](#lab-2-video-demonstration) |
| Recovery results | Actual outcomes for the remaining acceptance checks | Record after testing |

### Troubleshooting

<details>
<summary><strong>The website cannot be reached</strong></summary>

Check that the Gateway is powered and has printed an IP address and the web-server startup message. Use `http://` and the latest address. Check your laptop/phone can reach the same local network and that the access point permits communication between clients.

```powershell
Test-NetConnection <gateway-ip> -Port 80
```

A local laptop hotspot worked in the tested setup when the original network could not reach the Gateway reliably. A successful build or upload does not prove network reachability.

</details>

<details>
<summary><strong>The website shows State unavailable</strong></summary>

Keep RelayNode powered. Check its saved Mesh membership, current address, and Lights AppKey bindings. Verify [peer constants](Common/BLE/lab_mesh_addresses.h) match the phone's addresses. Look for `Relay reported state` in the Gateway log. Do not interpret unavailable as a confirmed OFF state.

</details>

<details>
<summary><strong>The LDR changes but the relay does not</strong></summary>

Check 3V3, common GND, and DO → GPIO27; calibrate the module's threshold. Confirm the sensor's Generic OnOff Server is bound to Lights and publishes to RelayNode's current address. The Sensor log records `Stable light published: dark / ON` or `bright / OFF` after accepted publications. Accepted sending is not proof of delivery.

</details>

<details>
<summary><strong>A web command changes again after using the sensor</strong></summary>

A new stable light change is another relay command and can replace the last web command. This is expected. Keep light steady when testing a manual command. The sensor's first stable reading after a restart can also update the output.

</details>

## Engineering Decisions

| Decision | Reason and trade-off |
| --- | --- |
| Three independent nodes | Separate sensing, actuation, and browser/network access; requires correct Mesh provisioning and peer addresses |
| Bluedroid in BLE mode | Matches the implemented ESP-BLE-MESH integration; Classic Bluetooth is disabled/released on classic ESP32; NimBLE is not selected |
| Digital LDR comparator | Simple bright/dark input and manual threshold adjustment; no calibrated lux value |
| Four stable samples, change-only publication | Reject brief threshold chatter and avoid continuously overriding a manual web command |
| Active-low relay initialized OFF | Match the tested module polarity and establish a known startup command |
| Immediate report plus bounded repeats | Improve state-report delivery without continual report traffic |
| Unacknowledged SET plus separate status | Keep send acceptance separate from relay confirmation; periodic GET covers missed reports |
| SSE plus HTTP POST | Browser needs streamed reports and occasional commands; polling covers stream failures without a WebSocket dependency |
| Bounded stream slots and worker cleanup | Limit resource use; additional pages fall back to polling |
| Embedded local web assets | No CDN or internet needed; changing the website requires rebuilding/uploading Gateway firmware |
| Separate live state and request history | Sensor updates remain visible without rewriting the browser user's past command |

## Limitations

- Reports describe the commanded GPIO state, not measured contacts, load current, or electrical power.
- Wireless delivery, scheduling, and browser execution introduce variable delay; no hard real-time guarantee is established.
- Native fakes cannot verify RF behavior, actual sockets, task scheduling on hardware, or physical relay switching.
- Only two simultaneous SSE workers are allowed; other browser pages use polling.
- Peer addresses and key indices are lab-specific; reprovisioning can require configuration/code updates.
- The HTTP control server has no application authentication or TLS; use only on a trusted, isolated lab network.
- PlatformIO's Espressif platform is not pinned, so future toolchain resolution may differ.
- Stack usage and long-duration/recovery performance have not been measured in this evidence run.
- The lab uses physical BLE Mesh boards. The host tests simulate selected interfaces, and the project has no full-board Wokwi simulation.

## Future Improvements

- Add wiring photos and dashboard screenshots for each node and operating state.
- Measure end-to-end latency, task stack high-water marks, heap use, and extended uptime.
- Record disconnect/reconnect, multiple-page, and Wi-Fi interruption recovery tests.
- Pin the tested PlatformIO/toolchain versions and automate host/static checks in CI.
- Add measured load feedback if actual contact or power confirmation is required.
- Consider configurable peer addresses and an explicit manual/automatic mode only if a future specification requires them.
- Extend static analysis to the firmware and ESP-IDF integration paths.

<a id="references"></a>

## References and Acknowledgments

- **README structure:** *Laboratory Activity 1.pdf*, BCA152 Microcontrollers, Asst. Prof. Paul Rodolf P. Castor, September 2026, section 55 (page 14); visual and evidence requirements in sections 56, 43–48, and 57–60. Adaptation scope is recorded in [README_REQUIREMENTS.md](docs/README_REQUIREMENTS.md).

- **Learning material:** [Espressif ESP-IDF BLE Mesh components](https://github.com/espressif/esp-idf/tree/master/components/bt/esp_ble_mesh).
- **Project reference:** [Internet of Things with ESP32 : Chapter 9](https://github.com/PacktPublishing/Internet-of-Things-with-ESP32/tree/main/ch9).
- **Relay module tutorial:** [ESP32 relay module and web server](https://randomnerdtutorials.com/esp32-relay-module-ac-web-server/).
- **Relay module datasheet:** [Handson Technology two-channel relay module](https://www.handsontec.com/dataspecs/2Ch-relay.pdf).
- **LDR module reference:** [ESP32 LDR module](https://esp32io.com/tutorials/esp32-ldr-module).
- **Dashboard assets:** Inter font and Lucide SVG icon attribution is included in [GatewayNode/web/licenses.txt](GatewayNode/web/licenses.txt).
- **README graphics:** The original silver-house banner is preserved. Badges use real Inter letter shapes, Simple Icons technology marks, and Lucide symbols. See [source and rebuild notes](docs/assets/README.md), [Inter notice](docs/assets/INTER-LICENSE.txt), and [Lucide license](docs/assets/sources/lucide/LICENSE), and [technology-logo source and license](docs/assets/sources/simple-icons/source.json).

<details>
<summary><strong>README typography and rendering</strong></summary>

GitHub controls the font used for normal README text. Custom badges preserve actual Inter typography by drawing shaped letters as SVG paths. The original black-and-white banner is kept unchanged. Body documentation remains native Markdown so it stays searchable, selectable, and usable with assistive technology.

Technology badges use monochrome Espressif, PlatformIO, Bluetooth, C++, HTML5, CSS, and JavaScript marks from Simple Icons. Lucide supplies generic Wi-Fi, section, and verification symbols. SVG assets work directly in GitHub without running React. The silver glow, reflections, and glass-style highlights are static SVG effects, with no animation or script dependency. Each badge has a text alternative, and verification results remain written out in the tables.

</details>

---

<div align="center">

**ESP32 Smart Home** · Local control · Bluetooth Mesh · Light automation

[Back to top](#esp32-smart-home)

</div>
