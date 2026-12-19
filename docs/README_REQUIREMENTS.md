# README requirements and implementation scope

Source: user-specified local **Laboratory Activity 1.pdf**, *Real-Time Multisensor Room Monitoring System*, BCA152 Microcontrollers, prepared by Asst. Prof. Paul Rodolf P. Castor. Section 55, page 14 supplies the README outline; sections 56, 43–48, and 57–60 describe visuals, verification, and the separate report.

The user requested applying this README structure to **ESP32 Smart Home**. This repository remains the existing three-node BLE Mesh project. No claim is made that the different Wokwi multisensor assignment has been implemented.

| PDF documentation requirement | Repository evidence / status |
| --- | --- |
| Project title and the 20 requested sections | Present in the order supplied for Lab 2. Hardware and host simulation scope are covered under Hardware / Simulated Components |
| System architecture diagram | README Mermaid diagram of Sensor, Relay, Gateway, browser |
| FreeRTOS task-communication diagram | README Mermaid diagram plus task and IPC tables |
| State-machine diagram | README Mermaid relay transition diagram; browser states explained separately |
| Wokwi circuit image | Not applicable to the implemented physical Mesh setup; no simulation/image fabricated |
| Finished-system screenshot | The README includes the October hardware demonstration video. Standalone hardware and dashboard photos are listed separately |
| Unit-test source and results | December 16 terminal screenshot of three host regression cases. The separate December 13 browser run recorded 24 passes |
| `pio test` | The root project runs the three Lab 2 Unity regression cases. The multisensor brief specifies separate alarm, navigation, and activity cases |
| `pio check` and findings interpretation | December 16 strict PlatformIO Check reports no findings in three host targets. The README explains the earlier findings and their resolution |
| Functional verification record | Historical hardware outcomes retained; recovery/endurance checks still pending; no new hardware run claimed |
| Task priorities, periods, stack sizes and IPC | Documented from source, including notification, counting semaphore, atomics, critical section |
| Required queue and mutex in multisensor assignment | Not present in this project's application code; spinlocks/atomics/counting semaphore are not mislabeled as mutexes or queues |
| ACTIVE/INACTIVE multisensor state machine | Not implemented; relay ON/OFF is a different behavior |
| Separate `docs/laboratory-report.pdf` | Not created by this README-only update; no report completion claim |
| Fault experiments, traceability, Hackster.io publication | Assignment-specific work not completed here; publishing to external services was not part of this request |

No source PDF is redistributed. Required headings were transcribed from section 55; documentation explains actual repository behavior. A full submission for the PDF's original assignment would require a separate implementation and verification effort, not renamed labels or decorative RTOS objects.
