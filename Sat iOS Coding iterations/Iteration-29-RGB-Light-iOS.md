# Ітерація 29 — RGB Light iOS

## Реалізація

- `Views/RGBLightControlView.swift` — вміст DeviceControlView. Power, відтінок і насиченість, swatch та 0–100% яскравості змінюються незалежно. Коло має окремі регулятори відтінку й насиченості для VoiceOver. Секція прокручується під карткою I27.
- `Classes/RGBLight/RGBLightModel.swift` — UI-модель, незалежні dirty-поля, latest-value scheduler і бар’єр збереження. Draft та підтверджені дані зберігаються окремо в пам’яті. Preview-адаптер живе лише у Debug.
- `Classes/RGBLight/DeviceSystemServices.swift` та `Views/DeviceSystemSettings.swift` — огляд і спільні форми Wi-Fi та часу. Сервіси приймають готовий `SATClient`, використовують `WifiCommands`, `TimeCommands` і `TimeSettings`. Підтвердження команд відрізняється від фактичного стану: підключення Wi-Fi звіряється через status, установлення UTC і зміни режиму та NTP — через перечитування. SSID передається як WireString, поле пароля захищене. Time summary відображає отриманий UTC і окремо показує відсутність джерела та дати синхронізації.
- `Views/SATPresentation.swift`, `Views/DeviceDetailsScreen.swift` — опційний тип контролів у чинному реєстрі виробів. Каталог не містить прив’язки RGB Light, тому виробничий маршрут існуючих пристроїв виглядає як у I27. Device Settings I27 не редизайнено.
- `Views/SATComponents.swift`, `Localizable.xcstrings`, `SATHomeiOS.xcodeproj/project.pbxproj` — розміри picker, локалізації en/uk/ru та підключення джерел до app target.

## Scheduler та збереження

```text
DeviceControlView → desired / confirmed у RGBLightViewModel
                 → одне завдання + останні dirty-поля
                 → RGBLightControlling на один сеанс
                 → типовий продуктовий адаптер → SATClient (після контракту)
```

Кожен рух змінює локальний draft синхронно. Є один worker, який очікує бажаної частоти, бере останній стан і накопичені dirty-поля, виконує зміну й перечитує фактичний стан. Ліміт задається як 10/20/30/60 Гц, початкове значення 10 Гц. Модель зберігає лічильники намірів, відправлень, coalescing і підтверджень та останню затримку підтвердження. Невдалу операцію не повторює автоматично. Якщо перечитування також не вдалося, показує неактуальний стан. Майбутній власник сеансу викликає invalidate при розриві й створює нову модель для нового сеансу.

Save блокує нові зміни, чекає спорожнення dirty-полів, бере фактичний стан через read-back та передає його адаптеру. Результати supported adapter можуть бути «прийнято», «підтверджено», «частково» або «невідомо». Production-адаптер відсутній, і фізичних записів немає.

## Залежності та блокери

> Таблиця відображає стан до оновлення SATProtocol від Embedded. Актуальний стан — у розділах нижче й у «Уточненні вимог».

| Залежність | Стан |
| --- | --- |
| Product ID і підтверджена ідентифікація | Не надано. Production-прив’язки в каталозі немає |
| Адреси та типи оперативних power/RGB/brightness | Не надано. Підготовлено локальну модель та інтерфейс адаптера |
| Запис оперативного стану RAM | Parameters у пакеті read-only. Реальний адаптер відкладено до firmware/API |
| Адреси та типи default Settings | Не надано. Save barrier готовий для підключення |
| Підтвердження Flash, partial і unknown outcomes | Очікується контракт. У Preview сценарій Save повертає «невідомо» |
| Джерело часу, остання синхронізація, точна validity semantics | Не надано. Поля зарезервовано, відображається «—». Відповідь readUTC .failed з 0 позначає невстановлений час |
| Notification-based update | Не підтверджено. Немає підписки на вигадані повідомлення |
| Активний session registry I28 | У фактичній робочій копії I28 пакет скомпільовано, а runtime працює через legacy BluetoothManager. Живого SATClient для нових форм немає. Raw ownership і наявні діагностичні маршрути збережено |
| Core Data `DeviceEntity` | У поточній iOS-моделі є `SavedSATDevice` і `SATHome`, які зберігаються в UserDefaults. Справжню Core Data subentity `RGBLightDeviceEntity` та міграцію сховища не додано. Модель приймає окремий локальний draft. Майбутня subentity матиме parent `DeviceEntity`, успадковані DeviceUID/Home і optional power, hue/saturation, brightness та updatedAt. Відновлення після перезапуску ще не реалізовано |
| Централізоване опитування | Потрібна прив’язка до живого реєстру I28. Є послідовне початкове читання і обмежений Wi-Fi status polling після явного Connect. Періодичний сеансовий polling і оновлення при reconnect не підключені |

## План перевірки

Для модельної перевірки потрібен керований адаптер із затримкою читання/запису. Перевірити серію швидких змін кожного поля, змішану серію, останнє значення після throttle, відсутність другого in-flight запису, помилку зі звіркою стану, завершення сеансу під час роботи й відсутність replay, а також save під час останнього запису та його результати. Core Data перевіряти в in-memory store після появи чинної базової сутності. Апаратну перевірку проводити після Product ID, контракту та окремого дозволу на записи.

Автоматичні тести, CatalogCheck і фізичні операції не запускалися.

## Результати збірки та Preview

- App-only Debug і Release успішно зібрано в Xcode для Olena’s iPhone. Застосунок не запускався. Після збірки відновлено активну схему Debug.
- Статичні Preview українською переглянуто на iPhone 17 Pro, iOS 26.3.1. Видно шапку I27, колірне коло, swatch, незалежні Power і яскравість, кнопку збереження та поля часу без фактичних даних. Огляд охопив видиму частину прокручуваної області. Жести, scheduler під навантаженням, вкладені форми в дії та граничні розміри Dynamic Type цими кадрами не перевірялися.
- [Light](Artifacts/Iteration-29/RGB-Light-Light.png) · [Dark](Artifacts/Iteration-29/RGB-Light-Dark.png)

## Оновлення SATProtocol від Embedded · 26.12.2026

### Джерело та зміни

- `SATProtocol.zip`, 167 262 байти, SHA-256 `4f46d95eb8c51ded36be4dcb9f1f3feee5398fc7ff15d580f7d59687e6aafab4`. Embedded описує джерело як firmware `74d8b96` із незакоміченими змінами RGB Light.
- Локальний пакет лишився в `Packages/SATProtocol/`. Інтегровану копію до оновлення звірено з еталоном I28 у SAT Management. Локальних vendor-відхилень до та після оновлення немає. Перенесено 10 змінених і 11 нових файлів. 43 ідентичні файли не перезаписувалися. Вилучень немає. Усі 64 файли після оновлення звірено з архівом за SHA-256.
- Змінені файли пакета: `Package.swift`, `README.md`, `CATALOG.md`, `BLUETOOTH.md`, `Sources/SATCatalog/Groups.swift`, `Sources/SATCatalog/Time.swift`, `Sources/SATProtocolTesting/CatalogCheck.swift`, `Tests/SATProtocolTests/CatalogCheckTests.swift`, `Tests/SATProtocolTests/LiveHostTests.swift` і `Tests/SATBluetoothTests/FormatTests.swift`. Нові файли — `Sources/SATProducts/RGBLight.swift` і десять файлів у `Docs/`, включно з `Docs/Examples/wifi.cases.json`. Ядро SATProtocol, транспорт SATBluetooth і Wi-Fi-каталог збігаються побайтово.
- У `SATHomeiOS.xcodeproj/project.pbxproj` додано продукт `SATProducts` до чинного app target і чинного package reference. Три попередні залежності збережено. Swift tools 5.9, мовні режими та deployment targets не змінювалися. App call sites, UI і життєвий цикл BLE не потребували правок.

### Контракт для наступного продуктового етапу

- `RGBLight.productID = 0xFC01` тепер є офіційним типізованим Product ID від Embedded. Він доступний у пакеті, але прив’язка в продуктовому реєстрі застосунку ще не ввімкнена.
- `RGBLightSettings` описує оперативні RAM Settings 1–3 і стартові Flash Settings 4–6. Це оновлює попередні припущення I29 про потрібний запис Parameters. Для save треба завершити попередні зміни, прочитати фактичні RAM-значення, записати startup Settings та оцінити кожен результат. Прийняття запису саме по собі не підтверджує збереження у Flash.
- `TimeParameters` і `TimeSource` доступні в SATCatalog. Майбутній екран може читати джерело, останню синхронізацію та валідність. Для старішої прошивки нові поля можуть бути недоступні.
- `CatalogCheck.rgbLight` доступний у вихідному коді `SATProtocolTesting`. Пакетні тести й вектори збережено. Embedded повідомляє про 47 protocol tests і 50 Bluetooth tests на Windows, збіг 26 операцій, 142 обмінів і 30 значень із C++, а також апаратну каталогізацію 15 settings, 5 parameters, 11 commands і 18 error points. Ці результати не перевірялися в Xcode.
- Попередній Preview і scheduler збережено. Для реального RGB Light лишаються активний реєстр сеансів I28, продуктовий адаптер, app registry, погоджене локальне збереження вибору та фізична перевірка. У фактичному застосунку досі працює legacy BluetoothManager. Оновлення пакета не вводить другий стек.

### Перевірка оновлення

- App-only Debug і Release успішно зібрано через Xcode `BuildProject` для Olena’s iPhone. Обидва графи містять `SATProducts`. У журналах є попередження про пропуск App Intents metadata через відсутність залежності від AppIntents. У Release немає `SATProtocolTesting`, `FakeCoreBluetooth` і `SAT_FAKE_BLUETOOTH`. Активну схему повернено на Debug.
- Перевірено публічні декларації `RGBLight.productID`, `RGBLightSettings`, `TimeParameters`, `TimeSource` і `CatalogCheck.rgbLight`. Перші чотири ввійшли до відповідних бібліотек app graph. `SATProtocolTesting` перевірено статично.
- `git diff --check` і перевірка синтаксису проєкту пройшли. Unit/UI/SwiftPM тести, CatalogCheck на пристрої та фізичні операції не запускалися. Застосунок не запускався. Коміт і push не виконувалися.

## Актуальна редакція RGB Light · реалізація типізованого контракту

- `Views/SATPresentation.swift` реєструє лише наданий Embedded `RGBLight.productID` (0xFC01) для RGB-контролів. `Views/DeviceDetailsScreen.swift` використовує затверджене generic artwork, якщо у виробу немає власного asset. Невідомі типи зберігають чинний маршрут, а Device Settings I27 і службові дії залишено як були.
- `Classes/RGBLight/RGBLightSATControl.swift` приймає один готовий сеансовий SATClient. Поточний стан читається одним readMany. Одиночна зміна записує один RAM-ключ, пакет змін — лише dirty-ключі одним writeMany із перевіркою результату кожного. RGB пакується в 0xRRGGBB незалежно від рівня яскравості. Збереження бере фактичний стан з read-back, використовує три startup-ключі, розрізняє accepted, rejected, partial і unknown. Після ACK читаються startup Settings і діагностика store/flashInitialization; це не доказ запису у Flash. `readDiagnostics()` надає точки initialization/output для майбутнього відображення в активному сеансі.
- `Classes/RGBLight/RGBLightModel.swift` об’єднує dirty-поля, не повторює старі мутації після помилки, читає стан після завершення жесту або спорожнення черги та оновлює стан раз на 1,5 с у спокої. Вікно між запитами визначається completion і вибраним лімітом 10/20/30/60 Гц. `invalidate()` призначено для власника активного сеансу; власника ще не підключено до застосунку. Save має окремий бар’єр.
- `Views/RGBLightControlView.swift` приймає готовий SATClient через окремий ініціалізатор і використовує той самий клієнт для RGB, Wi-Fi й часу. Чинний production-маршрут розпізнає RGB Light і показує недоступність керування, бо в цій копії застосунку ніхто ще не володіє живим SATClient.
- `Classes/RGBLight/DeviceSystemServices.swift` читає TimeParameters через readGroup, для старішої прошивки з відсутньою/непідтримуваною групою зберігає fallback на readUTC. Оброблено невстановлений час, межі UTC і read-back після ручної зміни. `Views/DeviceSystemSettings.swift` відображає джерело, останнє встановлення/синхронізацію та останнє вимірювання. У Wi-Fi додано ручне введення SSID, локальну перевірку байтів credentials, причини відмови addProfile та окремий стан отримання IP. Чинний Debug Wi-Fi test і DEV raw-консоль використовують попередні маршрути.
- `Localizable.xcstrings` доповнено en/uk/ru. Новий адаптер додано до app target через `SATHomeiOS.xcodeproj/project.pbxproj`. Vendor-файли не змінювалися.

### Блокери і неперевірене

| Пункт | Стан |
| --- | --- |
| Реальний BLE read/write, save і відновлення після reconnect | Типізований шлях реалізовано до межі ін’єкції SATClient. I28 ще використовує legacy BluetoothManager, тож життєвий цикл і живий шлях очікують реєстру та рішення щодо raw-режиму. Другий стек не додавався |
| `RGBLightDeviceEntity` і локальний persist | Виключено з I29 уточненням вимог (див. нижче) |
| Значення defaults у Flash | Доступні startup Settings. Протокол не має позитивного сигналу про завершення запису. Потрібна погоджена перевірка power cycle |
| Повні сценарії reusable Wi-Fi/часу | Підтвердження фізичних сценаріїв очікує активного сеансу. Є окремі типізовані операції, але немає спільного міжекранного координатора polling і діагностики |
| Тести, CatalogCheck, фізичні вимірювання | Не запускалися. План залишається вище та в §10.2 вкладення. Точну відгукливість, помилки, reconnect і Flash перевіряти на обох платах за окремим дозволом |

### Перевірка актуальної редакції

- App-only Debug і Release успішні для Olena’s iPhone. Є попередження Xcode про пропуск App Intents metadata через відсутність відповідної залежності. Release не містить тестового транспорту або fake CoreBluetooth. Активну схему відновлено до Debug.
- Переглянуто статичні українські Preview на iPhone 17 Pro з iOS 26.3.1. [Light](Artifacts/Iteration-29/RGB-Light-Contract-Light.png) · [Dark](Artifacts/Iteration-29/RGB-Light-Contract-Dark.png) · [Недоступно](Artifacts/Iteration-29/RGB-Light-Contract-Unavailable.png). Скриншоти не підтверджують жести, BLE або Flash.
- `plutil -lint` і `git diff --check` пройшли. Тести й фізичні операції не запускалися. Номер ітерації 29 збережено.

## Уточнення вимог · 26.12.2026

- Core Data і `RGBLightDeviceEntity` у межах I29 не реалізуються. Налаштування RGB Light локально не зберігаються. Єдине джерело стану — пристрій.
- Під час відкриття DeviceControlView застосунок читає з пристрою `isOn`, `color` і `brightness` (`RGBLightSettings` 1–3) і лише потім показує керування.
- Після перепідключення стан читається повторно.
- «Зберегти за замовчуванням» записує стартові налаштування у Flash пристрою (`RGBLightSettings` 4–6).
- Решта вимог I29 не змінилась.

### Зміни в коді

- `Classes/RGBLight/RGBLightModel.swift`: прибрано параметр `localSelection` і `Codable` у `RGBLightSelection`. Модель стартує порожньою й заповнюється лише з `readState()`.
- `Views/RGBLightControlView.swift`: публічний view обгортає внутрішній `RGBLightSessionView` з `.id(ObjectIdentifier(sessionClient))`. Новий `SATClient` після перепідключення означає нову модель і первинне читання. `.task { monitor() }` також читає стан при кожній появі екрана, зокрема після повернення з налаштувань, і далі раз на 1,5 с у спокої. Статус спокою — «Device state» / «Стан пристрою» замість «Local selection».
- `Localizable.xcstrings`: ключ «Local selection» замінено на «Device state» (en/uk/ru). Файл пересортовано за порядком Xcode (`localizedStandardCompare`). Записи з HEAD збережено без змін і в тому ж порядку. Ключі, додані раніше в I29, тепер стоять на своїх місцях за сортуванням, тож diff каталогу більший за змістовну зміну.
- Збереження у Flash не змінювалося: `writeMany` трьох startup-ключів, read-back startup Settings і діагностика `SettingsErrors.store` / `flashInitialization`. Протокол не дає позитивного підтвердження завершення запису у Flash.

### Перевірка

- App-only Debug успішно зібрано через Xcode `BuildProject`.
- Не перевірялося: Preview, тести, запуск застосунку, фізичне читання, перепідключення й запис у Flash. Живого власника `SATClient` у застосунку досі немає: виробничий маршрут показує недоступність керування.

## Відповідь Embedded: перемикання між SATClient і raw · 26.12.2026

- Підтримуваний спосіб перемикання — закрити поточне BLE-з’єднання й відкрити нове для іншого режиму. Один `BLETransport` весь час з’єднання має одного власника: `SATClient` або raw-термінал. Джерело — `Packages/SATProtocol/BLUETOOTH.md`, розділи «Владение и жизнь соединения» та «Диагностика без SATClient».
- Перехід у raw: зупинити опитування й нові запити RGB Light, викликати `transport.disconnect()`, прибрати старий `SATClient` зі стану застосунку, викликати `central.connect(deviceID)` і передати новий транспорт терміналу. Термінал надсилає цілі повідомлення через `send()` і єдиний читає `messages`.
- Повернення до RGB Light: закрити raw-транспорт, підключитися знову, створити новий `SATClient` і передати його типізованому адаптеру. Якщо raw-режим міг змінити стан світильника, перечитати стан перед відновленням керування.
- В обох напрямках можна використовувати той самий `BLECentral`. `connect()` можна викликати одразу після `disconnect()`: бібліотека дочекається закриття попереднього з’єднання. Автоматичного перепідключення бібліотека не має.
- Перемикання через повторну підписку в межах одного BLE-з’єднання публічний API `SATBluetooth` не передбачає. Змін у прошивці для цього сценарію не потрібно.
- Наслідок для I29: рішення щодо raw-режиму отримано. Поточна модель уже відповідає контракту: новий `SATClient` створює нову модель і викликає первинне читання. Сам власник сеансу на `BLECentral` у застосунку ще не реалізований.

## Закриття ітерації · 26.12.2026

Ітерацію закрито з відкритими питаннями. Рішення: повна заміна legacy `BluetoothManager` на `BLECentral` переноситься в I30.

### Відкриті питання

| Питання | Стан |
| --- | --- |
| Власник сеансу на `BLECentral` | Не реалізовано. Застосунок працює через legacy `BluetoothManager`, тому виробничий маршрут RGB Light показує недоступність керування |
| Перемикання `SATClient` ↔ raw | Контракт отримано від Embedded (див. розділ вище). Реалізація — в I30 |
| Читання при відкритті й після перепідключення | Реалізовано в моделі та view, на пристрої не перевірено |
| Збереження у Flash | Записуються startup Settings, потім виконується read-back і перевіряється діагностика. Позитивного підтвердження завершення запису у Flash протокол не дає. Перевірка через power cycle — після I30, за окремим дозволом |
| Скриншоти Preview | Наявні кадри в `Artifacts/Iteration-29/` показують старий статус «Локальний вибір». Перезняти після переходу в I30 |
| Тести, CatalogCheck, фізичні операції | Не запускалися |
| Diff `Localizable.xcstrings` | Пересортовано за порядком Xcode. Змістовна зміна — один ключ. Переглянути перед комітом |

### Обсяг I30

- Замінити legacy `BluetoothManager` на `BLECentral` у всьому застосунку: додавання пристрою, головний екран, екран пристрою, DEV-консоль, тестові екрани Wi-Fi і часу.
- Додати власника сеансу: один `BLETransport` має одного власника — `SATClient` або raw-термінал. Перемикання — `disconnect()` і новий `connect()`. Новий `SATClient` передається в `RGBLightControlView(sessionClient:)`; після повернення з raw стан перечитується.
- Після переходу перезняти Preview / скриншоти RGB Light.
