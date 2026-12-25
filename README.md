# SATHomeiOS

SATHomeiOS is a SwiftUI iOS app for discovering and interacting with Bluetooth Low Energy (BLE) peripherals. It scans for nearby devices, lets you open devices whose names contain `SAT`, and exposes the services and characteristics reported by the connected peripheral.

## Features

- Scan for nearby BLE peripherals.
- Display each discovered device's name and identifier.
- Connect to and disconnect from a selected `SAT` device.
- Discover the device's services and characteristics.
- Read characteristic values.
- Write UTF-8 strings with or without a response.
- Subscribe to notification and indication characteristics.
- Display the latest characteristic values and up to 50 incoming device messages.
- Show discovery, read, write, and subscription errors in the UI.

## Requirements

- macOS with Xcode installed.
- An iOS target with SwiftUI and CoreBluetooth support.
- A physical iPhone and a compatible BLE peripheral for meaningful testing.

The repository includes `SATHomeiOS.xcodeproj`, the app sources, test targets, and `Info.plist` with Bluetooth permission descriptions.

## Setup and run

1. Open `SATHomeiOS.xcodeproj` from this repository root in Xcode (the directory containing this README and `.git`).
2. Select the `SATHomeiOS-Debug` scheme.
3. In Signing & Capabilities, select your development team and adjust the bundle identifier if needed.
4. Select a physical iPhone as the run destination.
5. Build and run, then grant Bluetooth access when prompted.
6. Tap the scan area on the home screen. Tap a discovered device whose name contains `SAT` to open its details, then connect to inspect its services and characteristics.

## Build schemes

Both schemes are shared and stored in Git. Choose a scheme in Xcode's toolbar.

| Scheme | Configuration | Purpose |
| --- | --- | --- |
| `SATHomeiOS-Debug` | Debug for every action | Development with LLDB, unit tests and UI tests. |
| `SATHomeiOS-Release` | Release for every action | Optimized runs without LLDB, profiling and distribution archives. Tests belong to the Debug scheme. |

For distribution, select `SATHomeiOS-Release` before Product → Archive. An archive made with the Debug scheme uses Debug configuration.

The schemes share the app target, bundle identifier and signing settings; installing either build replaces the other on a device. Scheme selection does not change the current scenario stubs or enable a separate backend environment.

## Project structure

Debug LAN console and Windows/macOS stand instructions: [SC-002](Sandbox/SC-002-dev-console.md).

```text
.
├── SATHomeiOS.xcodeproj/       # Open this project in Xcode
├── Info.plist                 # Bluetooth permission descriptions
├── SATHomeiOSTests/
├── SATHomeiOSUITests/
├── Classes/
│   ├── Bluetooth/
│   │   ├── BluetoothManager.swift            # State, scanning, connection
│   │   ├── BluetoothManager+Messaging.swift  # SAT message exchange
│   │   ├── BluetoothManager+Delegates.swift  # CBCentralManager and CBPeripheral delegates
│   │   ├── BluetoothModels.swift             # Messages and phases
│   │   └── SATTransport.swift                # SAT UUIDs, write limits, fragments
│   └── Coordinator.swift       # Navigation path and shared Bluetooth manager
├── Scenarios/                  # Stubs that let a scenario run before the real implementation exists
├── Helpers/
│   └── DiscoveredDevice.swift  # Identifiable BLE peripheral model
├── Views/
│   ├── RootView.swift          # Navigation stack
│   ├── HomeView.swift          # Scanning and discovered-device list
│   ├── DeviceDetailsScreen.swift
│   └── Services.swift           # Service, characteristic, and BLE actions UI
├── Assets.xcassets/
├── Preview Content/
└── SATHomeiOSApp.swift         # Application entry point
```

## Configuration and BLE behavior

`BluetoothManager` creates the CoreBluetooth central manager, scans without a service UUID filter, and discovers all services and characteristics after connecting. Characteristic writes send the entered text as UTF-8 and are limited by the peripheral's maximum write length. Notification and indication subscriptions are enabled only when the characteristic supports them.

The app does not contain server endpoints, API keys, or other application credentials. BLE permissions and the connected peripheral's own services determine what can be discovered and used at runtime.

## Contributing

1. Create a branch for your change.
2. Keep changes focused and follow the existing SwiftUI/CoreBluetooth patterns.
3. Test Bluetooth flows on a physical iPhone with a compatible peripheral.
4. Include a clear description of behavior changes and any required target or permission configuration in your pull request.
