# SC-002 — Debug DEV Console через LAN

**Документ для embedded / стенда · 19.12.2026 · LAN protocol v1.** Описує фактичну реалізацію SATHomeiOS та її інтеграцію зі стендом ESP32. Ім’я початкового ТЗ не є версією: використано редакцію, де **iPhone — TCP-сервер, ПК — клієнт та ініціатор сеансу**.

Реалізація зберігається в репозиторії SATHomeiOS; її коміт потрібно відрізняти від базової ревізії нижче, яка ще не містить Dev console. Для передачі разом із цим MD потрібні `Tools/DevConsole/sat_console.py` та, для спільного USB/LAN-прогону, `Tools/DevConsole/hardware_check.py`. USB-частина використовує окремо наданий `SAT_BLE_iOS_Handoff`.

У документі: запуск на iPhone та Windows/macOS, будова реалізації, точний контракт JSONL, команди й події, приклад сценарію, апаратна перевірка та фактичні результати тестів.

Базова ревізія: `e36fc5c` (розділення Debug/Release). Джерело: наданий embedded-документ `SAT_iOS_DEV_Console_LAN_TZ.md`, редакція **19.12.2026**, у якій iPhone — сервер, ПК — клієнт. Це замінює попередній напрямок підключення. Реалізація й перевірки описані нижче; фізична приймальна перевірка ще потрібна.

## Зміни I30 · 26.12.2026 · BLECentral

Ці правила мають пріоритет над старішими описами нижче. Імена команд і подій та формат JSONL v1 не змінено.

- **`bt.connect`** відкриває з'єднання в режимі `terminal` (raw-повідомлення). Умови до кандидата Discovery ті самі.
  - Якщо з'єднання вже не `disconnected`/`failed`, повертається помилка `busy`.
  - `device` тепер ідентифікатор `BLEDevice.id`, а не `CBPeripheral.identifier`; сам UUID той самий.
- **`gatt.send`** працює лише в `terminal`. У режимі `control` (застосунок підключився для RGB, Wi-Fi чи часу) повертається помилка `control_mode`. Тоді спершу `bt.disconnect`, потім `bt.connect`.
- **`gatt.sent` / `gatt.failed` / `gatt.unknown` / `gatt.received`** надходять із `SATRawTerminal`. Повтор після 0x80 виконує бібліотека. «Зайнятий» означає `gatt.failed`, з'єднання лишається.
- **`gatt.status`:**
  - `maximumWriteWithResponse`, `maximumWriteWithoutResponse`, `fragmentWriteLimit`, `fragmentPayloadLimit` завжди `null`, бо бібліотека їх не віддає;
  - нове поле `mode`: `"control"`, `"terminal"` або `null`;
  - нове поле `invalidFragments`: число з транспорту або `null`;
  - `maximumMessageSize` лишається 1024.
- **Фази** в `bt.status` і `gatt.status`: `disconnected`, `connecting`, `ready`, `failed`. `preparing` більше не буває.
- **`rssi`** у `bt.devices` може бути `null`.
- `Tools/DevConsole/*.py` числових лімітів не вимагають, змін не потрібно.
- Не перевірено на стенді. Звіт: [I30](../Sat%20iOS%20Coding%20iterations/Iteration-30-BLECentral-iOS.md).

## Уточнення для embedded · збірка 1.0 (2)

- Нові тестові збірки розрізняємо через `CFBundleVersion`: для цієї передачі `CURRENT_PROJECT_VERSION=2` в Debug і Release, `MARKETING_VERSION=1.0`. `hello.appVersion` та `console.status.appVersion` отримують значення з Info.plist, не з hardcoded-рядка. Перед передачею наступної зміненої збірки підвищувати build number; дата встановлення не є ідентифікатором версії. Зміна build number сама по собі не змінює версію LAN-протоколу.
- У TCP options слухача явно задано `NWProtocolTCP.Options.noDelay=true`. Відповіді й події, як і раніше, проходять одну FIFO-чергу; пакетування, BLE та порядок підтверджень не змінено. Не вмикаємо Fast Open, не змінюємо ACK-політику Windows.
- Повідомлені embedded ~57 мс замість ~5 мс — спостереження стенда. Причина Nagle + delayed ACK залишається гіпотезою; `noDelay` вимикає Nagle за контрактом Network.framework, але фактичне усунення затримки потрібно підтвердити повторним Windows/iPhone-прогоном. `contentProcessed` не є ACK прикладного повідомлення від ПК.
- Поля `gatt.status` нижче є **контрактом iOS**, а не лише результатом одного вимірювання. Формулу змінено в коміті `f4b991b`; попередній ZIP передавав старішу редакцію документації. Для нової передачі `PROTOCOL.md` в архіві формується з поточного контракту цього MD.


## Сценарій

1. Встановити `SATHomeiOS-Debug`, відкрити Home → **Налаштування** (шестерня) → **Консоль розробника** (en: Dev Console). Вхід перенесено до Settings в I20; у Release його немає. В I21 вкладки консолі стали власним перемикачем (ідентифікатори `devConsoleTab-connection` / `devConsoleTab-journal`) замість системного segmented Picker.
2. Телефон і ПК підключити до однієї довіреної Wi-Fi-мережі без ізоляції клієнтів.
3. На телефоні задати порт (типово `8765`) і непорожній тестовий токен, наприклад короткий пароль стенда. Токен не пов’язаний із паспортом або довірою до SAT-пристрою. Його вводять однаково на iPhone й ПК.
4. Натиснути **«Увімкнути DEV Console»**. Скопіювати показаний IP телефона. Стан очікування означає фактичну готовність слухача.
5. ПК відкриває TCP-з’єднання, перевіряє `hello`, авторизується й надсилає команди. На телефоні видно IP ПК, статус і вкладку **«Події сеансу»**.
6. Можна повернутися на Home, відкрити інші екрани та продовжувати керування з ПК. Закриття клієнта залишає сервер увімкненим і не розриває BLE. Новий процес ПК підключається без натискань на телефоні.
7. **«Вимкнути DEV Console»** закриває слухач і клієнта та відновлює попередню політику блокування екрана.

Порт і токен заблоковані для редагування під час роботи. Опція утримання екрана діє весь час увімкненої консолі, включно з очікуванням клієнта. Налаштування токена зберігаються лише в оперативній пам’яті. Не залишати токен у коді, логах або Git.

У вкладці «Події сеансу» найновіша подія показується зверху. Внутрішній порядок подій, `seq` та хронологія JSONL-журналу на ПК залишаються прямими. Показуємо останні 200 записів.

Порт — ціле число `1…65535`. Токен — непорожній рядок до **256 байтів UTF-8**; короткий токен дозволений. Телефон відхиляє рядок лише з пробілів, але сам токен не обрізає й не змінює. На ПК потрібно передати точне значення з телефона. Увімкнення консолі не підключає SAT автоматично й не запускає сканування.

## README: ПК, Windows і macOS

Потрібен Python **3.9+**. LAN-клієнт використовує тільки стандартну бібліотеку. У прикладах замінити `192.168.1.25` на IP із телефона. Запускати з кореня репозиторію.

macOS:

```sh
python3 -B Tools/DevConsole/sat_console.py 192.168.1.25
python3 -B Tools/DevConsole/sat_console.py 192.168.1.25 --smoke --log sat-console.jsonl
```

Windows PowerShell:

```powershell
py -3 Tools/DevConsole/sat_console.py 192.168.1.25
py -3 Tools/DevConsole/sat_console.py 192.168.1.25 --smoke --log sat-console.jsonl
```

Токен запитується прихованим введенням. Для автоматизації клієнт також читає змінну середовища `SAT_CONSOLE_TOKEN`; не передаємо пароль через аргументи командного рядка. `--port` задає інший порт. `quit` завершує інтерактивний клієнт; `--smoke` перевіряє help/ping/status, завершує сеанс і підключається повторно. Токен вилучається з повідомлення `auth` перед записом JSONL.

Приклади інтерактивних команд:

```text
console.help
bt.status
bt.scan.start
bt.devices
bt.connect {"device":"PERIPHERAL-UUID"}
gatt.status {"device":"PERIPHERAL-UUID"}
gatt.send {"device":"PERIPHERAL-UUID","hex":"48656c6c6f"}
bt.disconnect {"device":"PERIPHERAL-UUID"}
quit
```

Вибирати саме UUID з `bt.devices`, не Serial Number чи BLE MAC. Для `bt.connect` потрібен валідний Discovery, відсутність конфлікту ідентичності й connectable-реклама. Відкрите вікно додавання стосується onboarding; консоль не створює дім і не змінює членство.

У сценаріях використовувати той самий клієнт:

```python
import asyncio
import os
import sys
sys.path.insert(0, "Tools/DevConsole")
from sat_console import SATConsole

async def main():
    client = SATConsole("192.168.1.25", token=os.environ["SAT_CONSOLE_TOKEN"])
    try:
        await client.connect()
        print(await client.request("console.ping"))
        # await client.wait_event("gatt.received", timeout=20, after=client.sequence)
    finally:
        await client.close()

asyncio.run(main())
```

Для довгих сценаріїв обробляти/вичитувати події. Черга невичитаних подій клієнта обмежена 1024: переповнення завершує сеанс із помилкою. `after` задає нижню межу `seq`, щоб не використати стару подію для нового кроку. Клієнт зберігає події, які прийшли перед відповіддю або перед викликом `wait_event`.

## Контракт і реалізація

| Частина | Файли | Відповідальність |
| --- | --- | --- |
| Ядро | `Classes/DevConsoleCore.swift` | Реєстр команд, схеми аргументів, JSONL, авторизація, відповіді, `seq`, HEX/CRC-32 |
| LAN | `Classes/DevLANServer.swift` | NWListener, Wi-Fi-адреса, один клієнт, дедлайни, черга запису, повторне очікування |
| BLE-модуль | `Classes/DevBLEModule.swift`, Debug-хуки в `Classes/Bluetooth/BluetoothManager.swift` (до I24 — `Classes/BlueManager.swift`) | Ті самі операції BluetoothManager і точні події приймання/завершення передач |
| Стан та UI | `Classes/DevConsoleModel.swift`, `Views/DevConsoleScreen.swift`, Home/Root/Coordinator | Екран, навігація, IP ПК, журнал, idle timer, foreground |
| Стенд | `Tools/DevConsole/sat_console.py`, `hardware_check.py` | Інтерактивний і сценарний клієнт, спільний журнал LAN/USB |

### Як побудовано

1. `Coordinator` володіє одним BluetoothManager на час життя застосунку та ліниво створює DevConsoleModel. Модель консолі не належить екрану; навігація її не знищує.
2. DevConsoleModel створює реєстр DevConsole, LAN-адаптер DevLANServer і модуль DevBLEModule. UI лише редагує налаштування, вмикає/вимикає сервер і показує стан.
3. DevLANServer приймає один TCP-клієнт. Для кожного підключення створюється новий DevSession зі своїми парсером, авторизацією та лічильником подій.
4. DevSession перевіряє повідомлення й передає команду в реєстр. DevBLEModule викликає публічні операції **того самого** BluetoothManager, яким користуються екрани. Другого CBCentralManager або паралельного BLE-транспорту немає.
5. Debug-хуки BluetoothManager передають факти з його callbacks: Discovery, зміни з’єднання, повне вхідне повідомлення, термінальний результат запису й помилки. Події не відновлюються опитуванням UI-журналу.
6. DevSession формує відповіді та події, а LAN-адаптер послідовно відправляє їх через одну обмежену чергу. Усі callbacks Network.framework доставляються на `.main`; доступ до BluetoothManager та моделей — на MainActor. Очікування мережі асинхронне.

- Сервер прив’язаний до Wi-Fi-адреси `en0`; перевага IPv4, за його відсутності — глобальний IPv6. Link-local IPv6 не показуємо як готову адресу для ПК. Bonjour й автоматичне виявлення відсутні.
- Перевірка шляху через NWPathMonitor; адреса додатково оновлюється кожні 2 с під час роботи. При зміні адреси закривається старий контрольний сеанс і перестворюється слухач. Готовність показуємо лише після `NWListener.ready`.
- У фоні закриваємо TCP-сеанс і слухач; після повернення в активний застосунок увімкнена консоль відновлює слухач. Роботу у фоні/після вивантаження не обіцяємо. BLE цими діями не вимикаємо.
- За Apple [TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy), прослуховування й приймання вхідних TCP-з’єднань не вимагають local-network access. Штучного Bonjour/outgoing-запиту для показу дозволу не додаємо. Якщо додамо операції, що потребують дозволу, додати відповідний usage description у Debug-конфігурацію.
- Тільки `#if DEBUG`: класи консолі, імпорти Network, маршрут, кнопка й хуки. Release не створює сервер або альтернативний BLE-транспорт.
- TCP без TLS — тільки довірена LAN. Це тестовий допуск, а не захищений експлуатаційний сеанс.
- TCP `noDelay=true` задається до створення NWListener, щоб застосовувати цю політику до прийнятих з’єднань. Це налаштування мережевого адаптера, не DevConsole чи BLE-модуля.

### JSONL v1

UTF-8, LF, до **16 КиБ перед LF**. Парсер підтримує довільні межі TCP-читань. Один коректний request — одна відповідь із тим самим рядковим `id` (1…128 байтів). Помилка JSON відхиляється без відображення сирого вмісту; переповнення завершує клієнтський сеанс.

```json
{"type":"hello","protocol":1,"appVersion":"1.0 (2)"}
{"type":"auth","protocol":1,"token":"<operator-input>"}
{"type":"auth","ok":true,"protocol":1}
{"type":"request","id":"42","command":"console.ping","args":{}}
{"type":"response","id":"42","ok":true,"result":{"pong":true}}
```

Авторизація — до 10 с. Неправильний токен/версія чи команда до авторизації закривають тільки цей клієнтський сеанс; слухач продовжує працювати. Другого клієнта відхиляємо, включно з періодом авторизації першого. Невідомі команди, зайві/неправильні аргументи повертають стабільні коди `unknown_command`, `invalid_arguments`. Для BLE також є `bluetooth_unavailable`, `device_not_found`, `discovery_invalid`, `busy`, `not_ready`, `write_limit`.

Черга виходу єдина для відповідей і подій: до **256 повідомлень / 256 КиБ**, включно з поточним записом. Переповнення або відсутність завершення запису протягом 10 с закривають клієнта з локальною діагностикою. Стару чергу й `seq` не переносимо в новий сеанс.

Авторизаційний дедлайн відраховується від готовності прийнятого TCP-з’єднання. При його спливанні сокет закривається; окрему JSON-відповідь про timeout не гарантуємо. Другий клієнт закривається без витіснення першого й без обов’язкового JSON-відхилення. Для нового сеансу завжди повторюються `hello → auth → auth.ok`.

### Відповідь, подія та кореляція

Приклад нижче — форма повідомлень, а не запис апаратного прогону. `device` потрібно замінити фактичним UUID із `bt.devices`; `operation` повертає телефон.

ПК → iPhone:

```json
{"type":"request","id":"42","command":"gatt.send","args":{"device":"11111111-2222-3333-4444-555555555555","hex":"48656c6c6f"}}
```

iPhone → ПК, передача прийнята:

```json
{"type":"response","id":"42","ok":true,"result":{"accepted":true,"operation":"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"}}
```

iPhone → ПК, усі фрагменти підтверджено Write With Response:

```json
{"type":"event","seq":17,"name":"gatt.sent","data":{"device":"11111111-2222-3333-4444-555555555555","operation":"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee","source":"console"}}
```

Окреме повністю прийняте повідомлення, наприклад штатне ехо прошивки:

```json
{"type":"event","seq":18,"name":"gatt.received","data":{"device":"11111111-2222-3333-4444-555555555555","size":5,"hex":"48656c6c6f","crc32":"f7d18982"}}
```

`id` корелює безпосередню відповідь. Це **не ключ дедуплікації**: повторний request, навіть із тим самим `id`, може знову виконати операцію. Генерувати унікальні ID й не повторювати команди з невідомим результатом автоматично. У цьому протоколі немає replay/resume журналу.

`operation` корелює термінальний результат прийнятого `gatt.send`. Вхідне `gatt.received` не містить operation/id попереднього запиту. Воно може прийти до `gatt.sent`, після нього або незалежно від відправок. Порядок ключів JSON не значущий. Клієнт має читати відповіді й події паралельно, а не припускати «наступний рядок — відповідь на останню команду».

### Команди та події

`console.help` описує аргументи всіх зареєстрованих команд. `console.ping`, `console.status`, `bt.status`, `bt.scan.start`, `bt.scan.stop`, `bt.devices` — без аргументів. `bt.connect`, `bt.disconnect`, `gatt.status` — рядковий `device` UUID. `gatt.send` — `device` та суцільний HEX `hex`, 1…1024 байти.

Події: `bt.state`, `bt.scan.started`, `bt.scan.stopped`, `bt.devices.updated`, `bt.connection.changed`, `gatt.state`, `gatt.sent`, `gatt.failed`, `gatt.unknown`, `gatt.received`, `gatt.error`. `seq` починається з 1 для кожного нового авторизованого сеансу. Операції керування з’єднанням прив’язуються до device UUID; для передачі `operation` — UUID створеного повідомлення. Відповідь на команду передує синхронно породженим нею подіям.

`gatt.sent` означає завершення всіх Write With Response, не прикладне підтвердження. Поточний менеджер при невизначеній доставці використовує `unknown`; консоль не підміняє це на `failed`. `gatt.received` публікується тільки після повного складання, містить `device`, `size`, `hex`, CRC-32/ISO-HDLC (як Python `zlib.crc32`). Не приписуємо вхідне повідомлення попередньому запиту. Після розриву LAN не повторюємо команди. Результат передачі старого консольного сеансу не публікується як результат нового; новий клієнт може запитати фактичний `gatt.status`.

`gatt.status` повертає обидва виміряні ліміти CoreBluetooth: `maximumWriteWithResponse` та `maximumWriteWithoutResponse`. Спільний із BLE-транспортом розрахунок: `fragmentWriteLimit = min(512, maximumWriteWithResponse, maximumWriteWithoutResponse)`, `fragmentPayloadLimit = max(0, fragmentWriteLimit - 2)`. Це довжина значення характеристики й корисних байтів SAT відповідно, не ATT MTU. Ліміти API читаємо перед кожним фрагментом; запис виконуємо через `.withResponse` та чекаємо його підтвердження. Межа `.withoutResponse` обмежує розмір звичайного ATT-запису, щоб не переходити до Prepare/Execute Write. Вже враховані API три байти ATT повторно не віднімаємо. Штучний потолок 20 байт усунуто; решта автомата, тайм-аути й підтвердження не змінюються.

### Точний довідник команд v1

Усі аргументи нижче обов’язкові, якщо наведені. Команди без аргументів приймають `args: {}`. Пропущений або `null` args також трактується як порожній об’єкт. Невідомі аргументи відхиляються. `console.help` є машинним довідником: повертає ім’я команди, description та список args із name/type/required/description.

| Команда | args | result та значення успіху |
| --- | --- | --- |
| `console.help` | `{}` | `commands`: відсортований за ім’ям список схем команд |
| `console.ping` | `{}` | `pong: true` |
| `console.status` | `{}` | `protocol: 1`, `appVersion` як `version (build)`, `modules: ["console", "bt", "gatt"]` |
| `bt.status` | `{}` | `available`, `state`, `scanning`, `connections` |
| `bt.scan.start` | `{}` | `accepted: true`; штатне сканування SAT service на 12 с; попередній список Discovery очищається |
| `bt.scan.stop` | `{}` | `accepted: true`; зупиняє сканування/очікування його старту |
| `bt.devices` | `{}` | `devices`: поточний список кандидатів Discovery, включно з невалідними |
| `bt.connect` | `device: String` | `accepted: true`; закінчення перевіряти за connection/gatt-подіями |
| `bt.disconnect` | `device: String` | `accepted: true`; це явна команда завершення BLE, на відміну від закриття LAN |
| `gatt.status` | `device: String` | Стан SAT-каналу та поточної передачі, поля наведено нижче |
| `gatt.send` | `device: String`, `hex: String` | `accepted: true`, `operation: String`; лише прийняття цілого бінарного повідомлення |

`device` — `CBPeripheral.identifier`, валідний UUID. Для status/disconnect/send він має бути відомим поточному BluetoothManager. Для connect додатково потрібен кандидат у результатах Discovery із валідними даними, без конфлікту серійних номерів і з connectable=true. Назва не є фільтром підключення. Після нового запуску додатка спочатку виконати сканування: наявність картки пристрою в локальному Home не є реєстром активних периферій консолі.

HEX у `gatt.send` — **суцільний** рядок `0…9`, `a…f`, `A…F`, без пробілів і префікса `0x`. Довжина — `2…2048` символів, парна. У LAN відправляється ціле повідомлення; двобайтові BLE-заголовки фрагментів додавати не потрібно.

`bt.status.state` — числовий raw value CoreBluetooth `CBManagerState`, `available` означає poweredOn. Елемент `connections` містить `device`, `phase`, `connected`, `error` (рядок або null). Фази: `disconnected`, `connecting`, `preparing`, `ready`, `failed`. `connected=true` не замінює `phase=ready`.

Поля одного елемента `devices`:

| Поле | Тип / значення |
| --- | --- |
| `device` | UUID-рядок периферії |
| `name` | Поточний `CBPeripheral.name` або null; не гарантоване повне поле Local Name з Advertising |
| `rssi` | Ціле число, dBm зі сканування |
| `connectable` | Bool |
| `serviceData` | Сирі SAT service data як HEX або null |
| `discoveryValid`, `identityConflict`, `selectable` | Bool; для вибору враховувати перевірки, не лише наявність UUID |
| `productID`, `serialNumber`, `flags`, `homeHint`, `protocolVersion` | Числа, присутні якщо SAT Data декодовано |
| `onboardingOpen` | Bool, присутній якщо SAT Data декодовано; не означає підтверджених прав |

`gatt.status` повертає `device`, `phase`, `ready`, `canSend`, `sending`, `activeOperation` (UUID або null), `maximumWriteWithResponse`, `maximumWriteWithoutResponse`, `fragmentWriteLimit`, `fragmentPayloadLimit` (числа або null), `maximumMessageSize: 1024`. Під час активної передачі `canSend=false`. Ліміти надаються лише для фізично підключеної периферії; MTU не виводимо. `fragmentWriteLimit` — поточна максимальна довжина фрагмента разом із заголовком; останній фрагмент повідомлення може бути коротшим.

#### Контракт лімітів gatt.status · protocol v1

| Поле result | Тип | Значення та одиниці |
| --- | --- | --- |
| `maximumWriteWithResponse` | integer або null | Фактичний результат `maximumWriteValueLength(for: .withResponse)` у байтах значення характеристики; може дозволяти long write, тому самостійно не визначає розмір SAT-фрагмента |
| `maximumWriteWithoutResponse` | integer або null | Фактичний результат `maximumWriteValueLength(for: .withoutResponse)` у байтах; консервативна межа звичайного ATT-запису, не команда змінити тип відправлення |
| `fragmentWriteLimit` | integer або null | `max(0, min(512, maximumWriteWithResponse, maximumWriteWithoutResponse))`; максимальна довжина значення характеристики разом із двобайтовим заголовком SAT |
| `fragmentPayloadLimit` | integer або null | `max(0, fragmentWriteLimit - 2)`; кількість корисних байтів SAT у повному фрагменті |
| `maximumMessageSize` | integer | Постійно `1024`; максимум цілого повідомлення, незалежно від лімітів одного запису |

Перші чотири поля — null, коли `CBPeripheral.state != .connected`. Якщо з’єднання є, але API повертає 0 або ліміт не вміщує заголовок і хоча б один байт даних, повертаємо виміряні числа та payload limit 0; не підставляємо 20/253/512 замість вимірювання. Самого `connected` недостатньо для надсилання: перевіряти `ready` і `canSend`.

Обидва API-ліміти перечитуються під час status і перед кожним вихідним фрагментом. Це знімок на момент запиту, а не гарантований розмір наступного запису на весь сеанс. Не віднімати ще 3 байти ATT: API вже повертає довжину значення характеристики. Запис завжди `.withResponse`, наступний фрагмент — після didWriteValueFor попереднього.

Приклад **умовних вхідних API-значень**, не оголошення гарантованого результату iOS для MTU 256:

```json
{"maximumWriteWithResponse":512,"maximumWriteWithoutResponse":253,"fragmentWriteLimit":253,"fragmentPayloadLimit":251,"maximumMessageSize":1024}
```

За таких значень 1024 байти утворюють 5 записів довжиною 253, 253, 253, 253, 22 байти. Поля є сумісним додаванням до v1: клієнт старої збірки має допускати відсутні нові поля, але не підміняти відсутність нулем або припущенням про MTU. Щоб відрізнити стару збірку з такою самою маркетинговою версією, використовувати appVersion з номером build.

### Повторна перевірка TCP-затримки

На Windows повторити той самий сценарій після встановлення збірки 1.0 (2). Зафіксувати hello/appVersion, версію стенда, час request/response за однаковим id і відступ від попереднього повідомлення телефона. Порівняти серії з відступами 1, 2, 3 мс та з більшим інтервалом. Не трактувати `gatt.sent` як TCP response на request: це окрема подія завершення BLE-запису. Для підтвердження саме мережевої причини потрібна TCP-траса; одиничний швидкий результат гіпотезу не доводить.

### Точний довідник подій v1

| name | data | Як обробляти на стенді |
| --- | --- | --- |
| `bt.state` | Як result `bt.status` | Оновлення стану Bluetooth |
| `bt.scan.started`, `bt.scan.stopped` | `scanning: Bool` | Зміна стану сканування; stopped також виникає при зупинці через connect |
| `bt.devices.updated` | `devices: [...]` | Повний актуальний список, а не один delta-елемент: новий конфлікт може змінити selectable іншого кандидата |
| `bt.connection.changed` | `device`, `phase`, `connected`, `error` | Чекати потрібного фактичного стану того самого UUID |
| `gatt.state` | Як `gatt.status`; мінімально `device`, `ready:false`, якщо платформний об’єкт уже відсутній | Парсити решту полів як необов’язкові; для старту передачі дочекатися ready/canSend |
| `gatt.sent` | `device`, `operation`, `source` | Write With Response завершено для всього повідомлення |
| `gatt.failed` | `device`, `operation`, `source` | Мапінг термінального стану `.failed`; поточні невизначені збої менеджер відносить до `.unknown` |
| `gatt.unknown` | `device`, `operation`, `source` | Немає підтвердження повної доставки; автоматично не повторювати |
| `gatt.received` | `device`, `size`, `hex`, `crc32` | Повністю зібране повідомлення; перевіряти байти й довжину, CRC — для зіставлення журналів |
| `gatt.error` | `device` (UUID або null), `message` | Діагностика транспорту; message не є стабільним машинним кодом |

`source` у термінальних подіях: `console` для відправки з поточного контрольного сеансу, `app` для відправки з UI. `seq` монотонно зростає лише в межах сеансу. У новому сеансі немає початкового replay: після авторизації потрібно явно запитати `bt.status`, `bt.devices`, `gatt.status`.

Старий BLE-сеанс може залишитися готовим після втрати LAN. Передача теж може завершитися без підключеного ПК. Її старий результат не переноситься в нову чергу; актуальний `gatt.status` показує тільки поточний стан, а не доказ попередньої доставки. Якщо потрібне прикладне підтвердження, його визначає окремий протокол поверх SAT-повідомлень.

### Помилки та дедлайни

Звичайна помилка команди:

```json
{"type":"response","id":"42","ok":false,"error":{"code":"busy","message":"An SAT transfer is already active"}}
```

| code / ситуація | Значення | Чи залишається TCP-сеанс |
| --- | --- | --- |
| `authentication_failed` | Неправильний токен, версія або повідомлення до auth | Ні; спроба відправити `type: auth, ok:false`, потім закриття |
| `invalid_json` | Рядок не є JSON-об’єктом | Так; `type:error`, без request id |
| `invalid_request` | Немає коректних type/id/command після auth | Так; `type:error`, без request id |
| `line_too_large` | Рядок перевищує 16 КиБ | Ні; діагностичний error, до auth — auth-відхилення |
| `unknown_command` | Команду не зареєстровано | Так |
| `invalid_arguments` | Зайві/відсутні аргументи, неправильний тип, UUID чи HEX | Так |
| `bluetooth_unavailable` | Bluetooth недоступний для scan/connect | Так |
| `device_not_found` | UUID не відомий поточному менеджеру | Так; спочатку Discovery |
| `discovery_invalid` | Кандидат не пройшов перевірки connect | Так |
| `busy` | Периферія вже не disconnected або передача зайнята | Так |
| `not_ready`, `write_limit` | SAT-канал не готовий або ліміт запису не дозволяє фрагмент | Так |
| `internal_error` | Непередбачена помилка handler | Так |
| Auth timeout, помилка TCP, переповнення виходу, send timeout | Сеанс завершується, причина фіксується на телефоні | Ні; JSON-повідомлення про причину не гарантується |

Локальний `DevOutbox` використовує помилку `outbound_overflow`, але не відправляє її як гарантовану протокольну response: при переповненні закривається сокет. Це важливо для клієнта: EOF/timeout не можна трактувати як успіх останньої BLE-команди.

| Обмеження | Реалізація |
| --- | --- |
| TCP auth | 10 с після готовності з’єднання |
| Один TCP send | До 10 с на завершення contentProcessed; це не прикладне підтвердження отримання ПК |
| TCP read block | До 4096 байтів; межі блоків не є межами JSONL |
| Рядок / вихідна черга | 16 КиБ перед LF / 256 повідомлень і 256 КиБ |
| Request ID | Рядок 1…128 байтів UTF-8 |
| BLE scan / connect | Штатні 12 с / 20 с |
| BLE send / очікування вхідного повідомлення | Штатні 15 с / 10 с; відсутність відповіді не скасовує вже отримані Write With Response |
| Журнал на телефоні / невичитані події Python API | 200 записів / 1024 події |

### Мінімальний автоматизований BLE-крок

Цей приклад працює з `SATConsole` із розділу запуску. Зберігати `start` **до** відправки, щоб `wait_event` не підібрав старе повідомлення. Ехо має бути попередньо ввімкнене штатною USB-командою прошивки.

```python
device = "UUID-FROM-BT-DEVICES"
start = client.sequence
accepted = await client.request("gatt.send", {"device": device, "hex": "48656c6c6f"})
operation = accepted["operation"]

terminal = await client.wait_event(
    "gatt.sent", lambda data: data.get("operation") == operation, timeout=20)
incoming = await client.wait_event(
    "gatt.received",
    lambda data: data.get("device") == device and data.get("hex") == "48656c6c6f",
    timeout=20, after=start)
assert incoming["data"]["size"] == 5
assert incoming["data"]["crc32"] == "f7d18982"
```

Це позитивний echo-приклад. Повний стенд має також обробляти `gatt.failed`/`gatt.unknown`, втрату каналу та дедлайни, а не чекати лише успішної події. Python API зберігає ранні події: отримання ехо до `gatt.sent` не втрачає повідомлення. Якщо задано `on_event`, події передаються callback і не буферизуються для `wait_event`; для сценаріїв з очікуванням використовувати типовий режим без callback.

### Як додати команду

Створити Debug-модуль, передати йому `DevConsole` та потрібну підсистему. Зареєструвати `DevConsole.Command(name:description:arguments:handler:)` через `console.register`, зазначити модуль через `console.addModule`. Обробник виконується на MainActor й повертає результат прийняття або кидає `DevFault`. Асинхронний результат публікувати як окрему подію з реальною кореляцією. Для цього не змінюємо JSONL, LAN-адаптер або BLE-автомат. Shell, довільний код, файли й ключі не експонуємо.

Реєстр підтримує типи аргументів `string`, `number`, `boolean`, `object`, `array` та required/optional. Модуль сам перевіряє предметні обмеження, наприклад UUID, діапазон довжини й доступність каналу. Приклад простої команди іншої підсистеми:

```swift
console.addModule("diagnostics")
console.register(.init(
    name: "diagnostics.version",
    description: "Diagnostic module version",
    arguments: []
) { _ in
    .object(["version": .integer(1)])
})
```

Це приклад розширення, не додаткова вже реалізована команда.

## Відтворюваний апаратний прогін

Без SAT-заліза це залишається планом приймання, а не пройденим тестом.

Для вже підключеного й готового SAT із увімкненим через його USB DEV-консоль `gatt echo on`:

```sh
python3 -B Tools/DevConsole/sat_console.py 192.168.1.25 --echo PERIPHERAL-UUID
```

Для одного ПК з ESP32 через USB і iPhone через LAN є окремий сценарій. Він **імпортує наявний `SatDevice` із handoff**, не переписує USB-стенд. Потрібен Python environment існуючого стенда з його `pyserial`; нових залежностей LAN не має. Закрити інші serial monitors. Сценарій змінює лише DEV advertising/echo, не прошиває, не скидає плату й не змінює NVS.

macOS:

```sh
python3 -B Tools/DevConsole/hardware_check.py 192.168.1.25 \
  --handoff-root /path/to/SAT_BLE_iOS_Handoff \
  --usb-port /dev/cu.usbmodemXXXX --log sat-hardware.jsonl
```

Windows PowerShell:

```powershell
py -3 Tools/DevConsole/hardware_check.py 192.168.1.25 --handoff-root C:\path\SAT_BLE_iOS_Handoff --usb-port COM5 --log sat-hardware.jsonl
```

Скрипт запускає існуючий контрольний advertising (Product ID `0x0405`, Serial `1258`), знаходить валідного унікального кандидата, підключає iPhone, чекає SAT ready. Перевіряє Hello і шаблон 1024 байти в обидва боки: ESP32 length/CRC/prefix, повне ехо, окрему передачу ESP32 → iPhone. Перевіряє повторне підключення LAN без втрати BLE, потім явне BLE-відключення/підключення й повторний обмін. LAN та USB-чанки записуються в один хронологічний JSONL-журнал. Для приймання також звірити кількість accepted/terminal за журналом та перевірити вимкнення консолі/блокування екрана на iPhone.

## Перевірки реалізації

### TCP noDelay та build number · 1.0 (2)

- Збірки Debug для iPhone й симулятора та Release для симулятора успішні. У зібраному Debug-iphoneos Info.plist перевірено `CFBundleShortVersionString=1.0`, `CFBundleVersion=2`.
- RunSomeTests: 11/11 DevConsoleTests пройдено.
- На Mac піднято тимчасовий harness із поточним DevLANServer/DevSession. Доданий тільки діагностичний getter параметрів у тимчасову копію джерела, без зміни алгоритму адаптера. На двох прийнятих з’єднаннях перевірено `NWConnection.parameters` → TCP `noDelay=true`; реальний Python-клієнт виконав auth, ping/status і reconnect.
- Ні Windows delayed ACK, ні зникнення затримки ~57 мс цей прогін не підтверджує. Повторний апаратний прогін залишається за embedded. Оновлену збірку 1.0 (2) в межах цієї перевірки на iPhone не встановлювали й поточний сеанс не перезапускали.

### Зняття обмеження 20 байт · 19.12.2026

- Спільний розрахунок `SATWriteLimits` використовується в `sendNextFragment`, перевірці `gatt.send` і діагностиці `gatt.status`.
- Unit-тест із вхідними API-лімітами `.withResponse=512`, `.withoutResponse=253` підтвердив 1024 байти за 5 фрагментів: довжини значень характеристики **253, 253, 253, 253, 22**. Корисні довжини SAT — **251, 251, 251, 251, 20**. Це тест розрахунку й побайтового складання, а не вимірювання iPhone.
- Перевірено менший ліміт `.withResponse`, максимум SAT 512, недопустимі короткі ліміти, сумісність із початковими 20 байтами та зміну лімітів між фрагментами. RunSomeTests: **22/22 unit-перевірки пройдено**. Збірки Debug і Release для iPhone успішні.
- Фактичні значення після MTU negotiation ще потрібно виміряти оновленою Debug-збіркою: після SAT ready виконати `gatt.status {"device":"PERIPHERAL-UUID"}` й зафіксувати обидва maximumWrite, fragmentWriteLimit і fragmentPayloadLimit. MTU 256 на стороні ESP32 сам по собі не підставляє значень у ці поля.
- Надіслати шаблон 1024 байти, зіставити на ESP32 п’ять звичайних Write Request та їх довжини з журналом `gatt.sent`/ехо; перевірити відсутність ATT Prepare/Execute Write. Підтвердження цього апаратного прогону поки немає.
- Раніше переданий ZIP `SAT_iOS_DEV_Console_2026-12-19.zip` є попереднім знімком документації: він не оновлюється автоматично разом із цим MD. Python-протокол сумісний із доданими полями status.

### Початкова реалізація консолі

- Swift Testing: JSONL з розрізаним UTF-8 і кількома рядками, точна межа 16 КиБ, допуск до команд тільки після auth, неправильні token/version, аргументи/невідомі команди, відповідь перед синхронною подією, новий seq після reconnect, інвалідація закритого сеансу, вихідна черга, HEX/CRC.
- Python: `python3 -B -m unittest discover -s Tools/DevConsole -p 'test_*.py' -v` — 5/5 пройдено; частковий hello, подія перед відповіддю, повторна авторизація, redaction токена, timeout без повтору, розрив, завеликий рядок.
- Мережевий smoke на Mac із **тими самими `DevLANServer` і `DevSession`**, скомпільованими в тимчасовий harness, і справжнім Python-клієнтом: пройдено ping/help/status, unknown command, неправильний токен, відмова другому клієнту без витіснення першого, 10-секундний auth timeout, розділені/об’єднані TCP-рядки, overflow 16 КиБ, повторні підключення та закриття порту після `stop()`. BLE у цьому harness не підміняли й не перевіряли.
- Під час мережевого smoke виправлено EINVAL при створенні слухача: порт уже задано в `requiredLocalEndpoint`, тому не передаємо його повторно через `NWListener(using:on:)`.
- RunSomeTests: **21/21** пройдено (19 unit-перевірок і 2 UI-сценарії за звітом Xcode, включно з наявним HOME → ADD → HOME). Новий UI-сценарій перевіряє порожній токен, його введення, ввімкнення, повернення на HOME, повторне відкриття без втрати стану й явне вимкнення.
- Поле токена використовує ASCII-клавіатуру й `oneTimeCode`: початкова password-евристика iOS пропонувала зберегти токен та перекривала HOME; це виявлено й усунуто UI-тестом.
- Фінальні `SATHomeiOS-Debug` та `SATHomeiOS-Release` для iPhone успішно збираються. У Release-бінарнику `nm` не знаходить типів DevConsoleModel/DevConsoleScreen/DevLANServer/DevBLEModule/DevSession/DevJSONL; `strings` не знаходить `console.help`/`console.ping`. У Debug відповідні типи присутні.
- Debug-збірку встановлено й успішно запущено на Olena’s iPhone через RunProject без дебагера. Консоль оператор вмикає явно на екрані; автоматичного запуску слухача немає.
- Термінальні BLE-події віддаються незалежно від обмеженої 50-рядкової UI-історії; навіть її витіснення не повинне приховати результат поточної передачі від консолі. Сам BLE-автомат не змінювався.
- Фізичний iPhone + ESP32, Windows, втрата/відновлення Wi-Fi та відновлення блокування екрана ще потребують апаратного прогону.
