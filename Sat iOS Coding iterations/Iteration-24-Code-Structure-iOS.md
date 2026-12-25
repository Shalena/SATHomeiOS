# Ітерація 24 — структура коду iOS (внутрішня)

Дата: 2026-12-25. Базовий HEAD `baf9a97`. Коміт локальний, push — за вказівкою користувачки.

**Внутрішня ітерація:** лише рефакторинг коду, без змін вигляду й поведінки. До Confluence і Figma не переноситься.

## Завдання

1. Розбити великий `Classes/BlueManager.swift` (632 рядки).
2. Перейменувати `RedesignTests` / `RedesignUITests`: назва прив’язана до ітерації редизайну, а не до того, що перевіряють тести.
3. Тримати окремо заглушки сценаріїв (стаби, що дають прогнати сценарій без реальної реалізації), наприклад `ScenarioPassport`.

Рішення користувачки: 1 — повне розбиття (варіант А), 2 — `AppearanceTests` / `AppearanceUITests`, 3 — `Scenarios/SC001/`; тести не запускати.

## Зміни

| ID | Що зроблено | Файли |
| --- | --- | --- |
| I24-001 | **`BlueManager.swift` розбито на групу `Classes/Bluetooth/`.** `BluetoothManager.swift` (стан, пошук, підключення, 198 рядків), `BluetoothManager+Messaging.swift` (надсилання SAT, фрагменти, характеристики), `BluetoothManager+Delegates.swift` (`CBCentralManagerDelegate`, `CBPeripheralDelegate`), `BluetoothModels.swift` (`BluetoothMessage`, `ExchangeMessage`, фази, `CharacteristicIdentifier`), `SATTransport.swift` (`SATTransport`, `SATWriteLimits`, `SATPendingWrite`, `SATMessageAssembly`). Код перенесено без змін логіки; файл переміщено через Xcode (історія Git зберігає перейменування) | `Classes/Bluetooth/*`, `project.pbxproj` |
| I24-002 | **Доступ.** Розширення в інших файлах не бачать `private`, тому стан, який вони змінюють, став `internal` (раніше `private` / `private(set)`), так само `beginScanIfPossible`, `failConnection`, `clearChannel`, `isSATTX`, `sendNextFragment`, `appendMessage`, `updateDelivery`; `CharacteristicIdentifier` і `SATPendingWrite` — `internal`. `private` лишилися `centralManager`, `scanRequested`, `discoveryErrorsByPeripheralID`, `connectionErrors` (setter), `sendSAT`. Документаційний коментар класу: стан лише для читання поза менеджером і його розширеннями. Компромісом погоджено (варіант А) | `Classes/Bluetooth/*` |
| I24-003 | **Тести перейменовано:** `RedesignTests` → `AppearanceTests`, `RedesignUITests` → `AppearanceUITests` (файли й типи; вміст тестів без змін) | `SATHomeiOSTests/AppearanceTests.swift`, `SATHomeiOSUITests/AppearanceUITests.swift` |
| I24-004 | **Заглушки SC-001 — у `Scenarios/SC001/SC001OnboardingStub.swift`:** `ScenarioPassport`, `ScenarioOnboardingService` (з `Coordinator.swift`) і кешована ідентичність `SATDiscoveryData(productID:serialNumber:)` (з `DiscoveredDevice.swift`, тепер розширення). Коментарі в `BluetoothManager.savedPeripheral` і `HomeView` посилаються на `Scenarios/`. Ключ UserDefaults `SC001.home.v1` не змінено, щоб не втратити збережений дім | `Scenarios/SC001/SC001OnboardingStub.swift`, `Classes/Coordinator.swift`, `Helpers/DiscoveredDevice.swift`, `Views/HomeView.swift` |
| I24-005 | **Документи:** правило 4 у `Sandbox/README.md` (код заглушок — лише в `Scenarios/<ID>/`); шляхи в `README.md`, `SC-001`, `SC-002` | `README.md`, `Sandbox/*.md` |

## Перевірки

| Перевірка | Результат |
| --- | --- |
| Debug-збірка застосунку, схема `SATHomeiOS-Debug`, Olena’s iPhone | Успішно; нові файли скомпільовано |
| Збірка для тестування (компіляція, без запуску), iPhone 17 Pro | Успішно; `AppearanceTests` і `AppearanceUITests` компілюються. Пункт призначення повернуто на Olena’s iPhone |
| Unit-тести `SATHomeiOSTests` (доповнення 2026-12-25, за згодою користувачки — лише unit), iPhone 17 Pro | **50/50 пройшли** (38 тестів, з параметризованими випадками — 50), зокрема `AppearanceTests`, фрагменти `SATMessageAssembly`, `SATWriteLimits` і заглушка `onboardingStubKeepsOneDeviceAndEncodesHome` |
| UI-тести `SATHomeiOSUITests` | **Не запускалися** (рішення користувачки) |
| Preview, фізичний iPhone | Не перевірялися; вигляд і поведінка не мали змінитися |

## Не перевірено

- UI-тести після перенесення коду.
- BLE на фізичному пристрої (пошук, підключення, обмін) — логіка перенесена без змін, але не прогнана.

## Наступний крок

За згодою — UI-тести й перевірка BLE на iPhone з пристроєм SAT.

Сценарій: [SC-001](../Sandbox/SC-001-first-device-ble.md). Знімок контексту: [Sandbox](../Sandbox/Snapshots/Розробка-ітерація-24.md). Попередня ітерація: [I23.4](Iteration-23-Part-4-Molecule-Add-Device-iOS.md).
