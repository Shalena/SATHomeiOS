# Ітерація 22 — картка стану підключення iOS

Дата: 2026-12-25. Базовий HEAD `e6940d5` (кінець ітерації 21). Коміт локальний, push — за вказівкою користувачки.

## Завдання

Єдиний вигляд картки стану підключення для «Підключення…» і «Підключено»: відрізняються лише текст та іконка. Картка `SATConnectionCard` у `Views/SATComponents.swift` використовується на екранах «Інформація про пристрій» (`DeviceDetailsScreen`) і «Обмін даними» (`DataExchangeScreen`), тож зміна діє на обох. Не змінювати тексти станів, локалізацію, логіку Bluetooth, кнопки й відступи екранів. Не видаляти `SATStyle.connected` / `SATStyle.connectedText` (їх використовують `Services.swift`, `DevConsoleScreen.swift`, `HomeView.swift`). Нових зображень і кольорів не додавати.

## Підсумковий стан

Картка в усіх станах, крім `.failed`, має звичайний вигляд картки з тінню. «Підключення…» і «Підключено» мають однакову висоту. Debug-збірка успішна. Тести: 61 пройдено, 1 впав (не пов’язаний із зміною), 1 пропущено.

## Зміни

| ID | Що зроблено | Файли |
| --- | --- | --- |
| I22-001 | **Тло.** Для всіх станів, крім `.failed`, — `satCardSurface()`: тло SATSurface, радіус 17, стандартна тінь карток. Для `.failed` — `satWarningSurface`, як раніше, без тіні. Раніше `.ready` мав блідо-бірюзове тло `SATStyle.connected`, і жоден стан не мав тіні | `Views/SATComponents.swift` |
| I22-002 | **Текст стану.** Для `.ready` колір `SATStyle.ink`, як у `.connecting` (раніше `SATStyle.connectedText`). Для `.failed` — `SATStyle.warningTitle`. Шрифт `.satFont(.status)` не змінено | `Views/SATComponents.swift` |
| I22-003 | **Іконка Bluetooth у `.ready`.** Наявна `SATStyle.icon("SATBluetooth")` 14×22, колір `SATStyle.information`, по центру рамки 30×30 — розмір `SATLoader`, тож висота картки не змінюється під час переходу «Підключення…» → «Підключено». `SATLoader` у `.connecting` / `.preparing` не змінено. Відстань між текстом та іконкою 16, внутрішні відступи 16 — як були | `Views/SATComponents.swift` |
| I22-004 | **Вигляд картки винесено** в приватну `SATConnectionCardContent(phase:error:)`; `SATConnectionCard` лише передає їй стан і помилку з `BluetoothManager`. Поведінку не змінено: текст помилки з `connectionErrors` і його колір такі самі. Додано Preview «Connection card — світла / темна» зі станами `.connecting`, `.ready`, `.failed`. У Preview використано наявний ключ помилки `"Connection timed out. Try again."`: перший варіант з українським текстом Xcode додав до каталогу як новий ключ, цю зміну каталогу відкочено | `Views/SATComponents.swift` |

Тексти станів, локалізацію, логіку Bluetooth, екрани `DeviceDetailsScreen` / `DataExchangeScreen`, кольори й ассети не змінено. `SATStyle.connected` і `SATStyle.connectedText` залишено.

## Перевірки

| Перевірка | Результат |
| --- | --- |
| Debug-збірка (Xcode) | Успішно, нових попереджень немає (лише стандартна примітка AppIntents metadata) |
| Preview, iPhone 17 Pro, uk | [Світла](Artifacts/Iteration-22/connection-card-light.png), [темна](Artifacts/Iteration-22/connection-card-dark.png). «Підключення…» і «Підключено» — однакове тло з тінню й однакова висота (110 px на знімку в обох); іконка Bluetooth бірюзова; «Не вдалося підключитися» — червоне тло без тіні |
| Preview, iPhone SE, AX 5 | [Знімок](Artifacts/Iteration-22/connection-card-SE-AX5.png). Текст не обрізається. «Підключення…» розривається посередині слова («Підключенн / я…»), бо поруч стоїть іконка; верстку рядка не змінювали, так було й раніше |
| Тести (2026-12-25, за згодою користувачки; усі наявні: `SATHomeiOSTests` + `SATHomeiOSUITests`, симулятор iPhone 17 Pro, iOS 26.3.1) | **63 тести: 61 пройдено, 1 впав, 1 пропущено.** Впав `ColorBookTests/legacyIconMasksKeepDimensionsAndTransparentBackground()` (`ColorBookTests.swift:52`): тест рендерить іконку `SATSettings`, а такого ассета немає ще до I21 (є `SATSettingsVector`); зафіксовано у звіті I21. Пропущено `LogoUITests/testAppIconOnHomeScreenAndSearch` власною умовою тесту. Після тестів активний пункт запуску повернуто на iPhone користувачки |
| Після тестів | Змінено лише текст помилки в Preview (на наявний ключ); збірка й Preview повторно успішні, тести повторно не запускалися |
| Фізичний iPhone (2026-12-25, перевірила користувачка) | Перевірене виглядає добре. **Стан «Підключено» не перевірено:** пристрій SAT не працює, тож цей стан підтверджено лише в Preview |

## Відкриті питання

1. **`ColorBookTests` посилається на відсутній ассет `SATSettings`.** Оновити тест на `SATSettingsVector` чи прибрати цей рядок?
2. **Розрив слова «Підключенн / я…» на AX 5.** Можна ставити іконку під текст на AX-розмірах, як у `SATDeviceIdentityView`. Потребує рішення, бо змінює верстку.

## Наступний крок

Коли пристрій SAT запрацює, перевірити на iPhone стан «Підключено» і перехід «Підключення…» → «Підключено» на обох екранах. Рішення щодо відкритих питань можна відкласти (за рішенням користувачки 2026-12-25).

Сценарій: [SC-001](../Sandbox/SC-001-first-device-ble.md). Знімок контексту: [Sandbox](../Sandbox/Snapshots/Розробка-ітерація-22.md). Попередня ітерація: [I21](Iteration-21-Settings-Screens-iOS.md).
