# SATProtocol — всё для приложения SAT

**Последнее содержательное изменение:** 2026-12-26

**Изменение** — пакет стал единственным: в него вошла документация из `SAT_Mobile_Integration`, добавлен модуль `SATProducts` с описаниями изделий.

Пакет содержит библиотеку на Swift и описание устройств SAT. Ничего другого для разработки приложения не нужно.

Библиотека читает и пишет настройки, читает параметры и ошибки и вызывает команды SAT-устройства. Она занимается форматом сообщений и порядком запросов. Байты по BLE передаёт отдельный модуль `SATBluetooth`. Остальные модули не зависят от Foundation, CoreBluetooth и iOS, поэтому работают и в тестах без телефона.

Пакет сверен с прошивкой ESP32-S3 и ESP32-C3 на коммите `74d8b96` с незакоммиченными изменениями RGB Light, 2026-12-26. До первого выпуска протокол и объекты ещё могут измениться. **Авторизации пока нет:** каждый телефон рядом получает права владельца.

## Документы

| Нужно | Документ |
| --- | --- |
| Подключить библиотеку и пользоваться ей | Этот файл |
| Найти устройство и соединиться | [BLUETOOTH.md](BLUETOOTH.md) |
| Понять, что гарантируют настройки, параметры, ошибки и команды | [Модель устройства](Docs/Device_Model.md) |
| Сделать приложение для светильника | [RGB Light](Docs/RGB_Light.md) |
| Сделать экран Wi-Fi | [Сценарии](Docs/WifiManager_Scenarios.md), затем [команды](Docs/WifiManager_API.md) |
| Показать и установить время | [Time API](Docs/Time_API.md) |
| Узнать пределы, значения по умолчанию и точки диагностики | [Каталог объектов](Docs/Object_Catalog.md) |
| Описать новое изделие или объект на Swift | [CATALOG.md](CATALOG.md) |
| Проверить плату без своего приложения | [Первое испытание с iPhone](Docs/iPhone_First_Test.md) |
| Разобрать байты или написать клиент на другом языке | [Прикладной протокол](Docs/Application_Protocol.md), [GATT-транспорт](Docs/GATT_Transport.md) |

Пути вида `Golosock_lib/…` и `verification/…` в тексте и комментариях относятся к репозиторию прошивки. Для работы с пакетом он не нужен.

## Состав

| Продукт | Содержание | Куда подключать |
| --- | --- | --- |
| `SATProtocol` | Протокол и сериализация. О конкретных устройствах ничего не знает | Приложение |
| `SATCatalog` | Общие объекты устройств: команды Wi-Fi и времени, настройки и параметры времени, диагностические точки. [Правила каталога](CATALOG.md) | Приложение |
| `SATProducts` | Описания изделий: Product ID, адреса и типы их объектов. Сейчас это [RGB Light](Docs/RGB_Light.md) | Приложение |
| `SATBluetooth` | Поиск устройств SAT и соединение по BLE. [Инструкция](BLUETOOTH.md) | Приложение |
| `SATProtocolTesting` | `TestTransport` — устройство в памяти, `CatalogCheck` — сверка каталога с устройством | Тесты и SwiftUI Preview |

## Подключение к Xcode

1. Получить каталог `SATProtocol`. По URL репозитория его подключить нельзя: Xcode ищет `Package.swift` в корне, а пакет лежит в подкаталоге.
2. **File → Add Package Dependencies… → Add Local…**, выбрать каталог.
3. Добавить `SATProtocol`, `SATCatalog`, `SATProducts` и `SATBluetooth` к цели приложения, `SATProtocolTesting` — к цели тестов.

Нужны Xcode 15 или новее и iOS 15 или новее. Версия `swift-tools-version: 5.9` выбрана по самому старому компилятору, которому хватает возможностей для этого кода. Более новый Xcode собирает пакет в режиме языка Swift 5, а приложение при этом может использовать режим Swift 6. Повышать версию стоит, только если понадобится возможность нового компилятора.

## Быстрый старт

```swift
import SATProtocol
import SATCatalog

func showDevice(over transport: any MessageTransport) async throws {
	let device = SATClient(transport: transport)

	let interval = try await device.settings.read(TimeSettings.sntpInterval)	// UInt32
	print("Синхронизация каждые \(interval) ч")

	let wifi = try await device.commands.invoke(WifiCommands.status).response
	print("Wi-Fi: \(wifi.ssid), адрес \(wifi.ip)")
}
```

Вызывать `SATClient` можно из любых задач: он отправляет по одному запросу в порядке вызовов.

## Один клиент на соединение

`SATClient` создаётся после подключения и живёт до разрыва. Он один читает все сообщения соединения, поэтому второй клиент на том же соединении создавать нельзя: опоздавший ответ на запрос первого он может принять за свой. Храните клиент там же, где само соединение, а не в экране.

| Событие | Что делать с клиентом |
| --- | --- |
| Операция закончилась ошибкой или по тайм-ауту | Пользоваться дальше. Опоздавший ответ он узнает по номеру и отбросит |
| Задача отменена, экран закрыт | Пользоваться дальше |
| Соединение пропало (`.connectionLost`, `.notConnected`) | Удалить. После переподключения создать новый транспорт и новый клиент |

Начальный номер запроса случайный. Это лишь уменьшает вероятность совпадения с чужим сообщением и правило одного клиента не отменяет.

## Подключение по BLE

Соединение, фрагменты и повторы при занятом устройстве берёт на себя модуль `SATBluetooth`. Поиск, жизнь соединения и переход с собственного кода описаны в [его инструкции](BLUETOOTH.md).

```swift
let central = BLECentral()	// Один на приложение
let transport = try await central.connect(device.id)
let client = SATClient(transport: transport)
```

Для другого канала связи нужен свой `MessageTransport`:

- **`send`** передаёт одно целое сообщение и возвращается, когда устройство приняло его полностью. Повторять принятое сообщение нельзя.
- **`messages`** выдаёт только целые сообщения. При разрыве поток нужно завершить.
- **Отмена.** По истечении срока или при отмене вызова библиотека отменяет задачу `send`. Следующее сообщение она не начнёт, пока `send` не вернётся.
- **Разрыв.** Для нового соединения создаются новый транспорт и новый `SATClient`.

## Настройки

`SettingKey` связывает адрес настройки с её типом. Настройки времени уже описаны в `TimeSettings`.

```swift
let server = try await device.settings.read(TimeSettings.sntpServer)	// String
try await device.settings.write("pool.ntp.org", to: TimeSettings.sntpServer)
try await device.settings.write(6, to: TimeSettings.sntpInterval)
print("Был \(server)")
```

Свою настройку достаточно описать одной строкой:

```swift
enum BoilerSettings {
	static let target = SettingKey<Float>(SATGroup(rawValue: 40), 1)	// Условный адрес
}
```

Тип должен точно совпадать с типом настройки в прошивке. Библиотека ничего не преобразует, даже `UInt8` в `UInt32`. При чтении одной настройки устройство не сообщает тип. Другая ширина приведёт к ошибке, а ошибку в типе той же ширины (`Int32` вместо `UInt32`) заметить нельзя. Проверить тип можно через `describe`.

Несколько настроек сразу:

```swift
let records = try await device.settings.readMany([TimeSettings.mode.address, TimeSettings.sntpInterval.address])
if let mode = try records.get(TimeSettings.mode), let hours = try records.get(TimeSettings.sntpInterval) {
	print("Режим \(mode), интервал \(hours)")
}

let results = try await device.settings.writeMany([
	SettingWrite(TimeSettings.prioritySNTP, 3),
	SettingWrite(TimeSettings.priorityPhone, 2),
])
if results.contains(where: { $0 != .ok }) { print("Записано не всё: \(results)") }
```

`writeMany` — не транзакция: часть значений может записаться, а часть нет. Результаты идут в порядке запроса. Все настройки группы читает `readGroup`. Он сам запрашивает столько страниц, сколько нужно.

`get` с ключом ищет значение среди уже прочитанных и запросов не отправляет:

| Результат | Что это значит |
| --- | --- |
| Значение | Прочитано, тип совпал с ключом |
| `nil` | Такой записи нет: объекта нет или он недоступен этому клиенту |
| Ошибка `AccessFailure` | Устройство отказало именно в этой записи |
| Ошибка `WireError.typeMismatch` | Тип ключа не такой, как у объекта: каталог не подходит к прошивке |

Если `readMany` получил один адрес несколько раз, `get` вернёт первую запись. Остальные доступны по своим местам: `records[2].get(UInt32.self)`. Ключ настройки к прочитанным параметрам не подойдёт, и наоборот: такой код не скомпилируется.

## Метаданные

По метаданным можно построить экран настроек, не зная их заранее. Имён в них нет.

```swift
for item in try await device.settings.describeGroup(.time) {
	let info = item.info
	guard info.isReadable else { continue }

	let value = try await device.settings.read(item)	// Тип берётся из описания
	switch info.description {
	case .numeric(_, let min, let max, _, let unit)?: print("\(item.address): \(value), от \(min) до \(max), единица \(unit.rawValue)")
	case .enumeration(_, let values)?: print("\(item.address): \(value) из \(values)")
	case .plain(let defaultValue)?: print("\(item.address): \(value), по умолчанию \(defaultValue)")
	case nil: print("\(item.address): \(value), до \(info.capacity ?? 0) байт")
	}
}
```

Значение неизвестного заранее типа — это `SATValue`, перечисление с регистром на каждый тип. Точное значение возвращает `get`: `try value.get(Float.self)`. У другого типа он бросит `WireError.typeMismatch`.

`listGroups`, `listIDs`, `describe` и `describeGroup` одинаково устроены у настроек, параметров и команд. У ошибок метаданных нет, только списки. Незнакомая группа возвращается как `SATGroup` с её номером.

Длинная группа делится на страницы, и `describeGroup` собирает их сам. Ошибка `.refused(.bufferTooSmall)` означает другое: одно из описаний не помещается даже в пустую страницу. Тогда получите номера через `listIDs` и опишите объекты по одному. Библиотека не делает этого сама, чтобы один вызов не превращался в сотню запросов. В нынешних прошивках таких описаний нет.

## Параметры

Параметры — текущие показания устройства, только для чтения. Методы те же, что у настроек.

```swift
let temperature = ParameterKey<Float>(SATGroup(rawValue: 40), 1)	// Условный адрес
let degrees = try await device.parameters.read(temperature)
let info = try await device.parameters.describe(temperature.address)
print(degrees, info.unit == .celsius ? "°C" : "")

let all = try await device.parameters.readGroup(temperature.address.group)
let same = try all.get(temperature)	// Float?, без нового запроса
print(same ?? .nan)
```

### Периодический опрос

Следующий опрос начинайте после ответа на предыдущий. Если запускать их по таймеру, то при задержке ответа запросы будут копиться в очереди.

```swift
let polling = Task {
	while !Task.isCancelled {
		do {
			for record in try await device.parameters.readGroup(SATGroup(rawValue: 40)) { print(record) }
		} catch SATError.timeout {
			// Чтение можно просто повторить в следующий раз
		}
		try await Task.sleep(nanoseconds: 1_000_000_000)
	}
}
polling.cancel()	// Когда экран закрыт
```

- Читайте группу одним `readGroup`, а не каждый параметр отдельно.
- На одно соединение достаточно одного цикла. Экраны пусть берут готовые значения из модели.
- Отменённый вызов сразу покидает очередь, даже если устройство не отвечает.
- Размер очереди не ограничен, запросы в ней не объединяются и не пропускаются.

## Ошибки

```swift
for error in try await device.errors.readGroup(.wifi) where error.isActive {
	print("\(error.address): тип \(error.type.rawValue), состояние \(error.state.rawValue)")
}

let connection = try await device.errors.read(WifiErrors.connection)
if connection.state == .disconnected { print("Wi-Fi отключён") }
```

Известные точки перечислены в `WifiErrors`, `TimeErrors`, `SettingsErrors` и `BluetoothErrors`.

Это состояние точек контроля самого устройства. Ошибки обмена приходят как `SATError`.

## Команды

Команда возвращает `CommandResult`: `.ok` или `.failed`. Данные ответа есть в обоих случаях, потому что в них бывает причина отказа.

```swift
let scan = try await device.commands.invoke(WifiCommands.scan, timeout: 40)	// Сканирование длится около 5 с
for network in scan.response.networks where !network.ssid.isEmpty {
	print("\(network.ssid)  \(network.rssi) dBm")
}

let (name, password) = ("Дача", "example-password")	// Ввёл пользователь
let network = WifiAddProfile(ssid: try WireString(name), password: password)
switch try await device.commands.invoke(WifiCommands.addProfile, network) {
case .ok(let added):
	// ok значит, что подключение началось. Чем оно закончилось, покажет status.
	let start = try await device.commands.invoke(WifiCommands.connect, added.index)
	print(start.isOK ? "Подключается" : "Код ESP-IDF \(start.response)")
case .failed(let refused) where refused.result == .duplicateSSID:
	print("Такая сеть уже есть")
case .failed(let refused):
	print("Отказ \(refused.result.rawValue)")
}
```

SSID имеет тип `WireString`: имя сети — это до 32 любых байт, не обязательно UTF-8. Для показа есть `description`, для точного текста — `text`, который равен `nil` у некорректного UTF-8. В запрос передавайте тот же `ssid`, что пришёл в `scan`.

`print` и `dump` не показывают пароль из `WifiAddProfile`. Сырые сообщения с паролем в журнал не пишите.

Порядок действий на экране Wi-Fi описан в [сценариях](Docs/WifiManager_Scenarios.md).

### Время

Устройство принимает время вручную только в ручном режиме.

```swift
let seconds = Int64(Date().timeIntervalSince1970)
try await device.settings.write(.manual, to: TimeSettings.mode)
guard try await device.commands.invoke(TimeCommands.setUTC, seconds).isOK else { return }

switch try await device.commands.invoke(TimeCommands.readUTC) {
case .ok(let utc): print(Date(timeIntervalSince1970: TimeInterval(utc)))
case .failed: print("Время ещё не установлено")
}
```

Ручной режим сохраняется после перезапуска. Чтобы устройство снова брало время из сети, запишите в `TimeSettings.mode` значение `.automatic`.

## Новая структура

Структура описывается один раз, списком полей. По нему работают и чтение, и запись. Порядок полей — как в `WireFields<T>` прошивки.

```swift
struct Schedule: WireStructure {
	var mode = Mode.off
	var name = ""				// char name[17]
	var days: [Bool] = Array(repeating: false, count: 7)
	var points: [Point] = []	// uint8_t count; Point points[8]

	static var wireFields: [WireField<Schedule>] {
		[
			.value(\.mode),
			.string(\.name, capacity: 17),
			.array(\.days, count: 7),
			.count(of: \.points, as: UInt8.self, capacity: 8),
			.items(\.points),
		]
	}

	struct Point: WireStructure {
		var minute: UInt16 = 0
		var temperature: Float = 0

		static var wireFields: [WireField<Point>] { [.value(\.minute), .value(\.temperature)] }
	}

	enum Mode: UInt8, WireEnum { case off, heating, cooling }
}
```

| Прошивка | Поле структуры | Запись в `wireFields` |
| --- | --- | --- |
| Число, `bool` | `Int8`…`UInt64`, `Float`, `Double`, `Bool` | `.value(\.x)` |
| `enum class E : uint8_t` | Тип `WireEnum` | `.value(\.x)` |
| Вложенная структура | Другая `WireStructure` | `.value(\.x)` |
| `char s[N]` | `String` или `WireString` | `.string(\.x, capacity: N)` |
| `T a[N]`, всегда N элементов | `[T]` | `.array(\.x, count: N)` |
| Счётчик и `counted(...)` | Один массив `[T]` | `.count(of:as:capacity:)` и дальше `.items` |

- У всех полей должны быть начальные значения: чтение начинается с `init()`.
- Счётчик отдельным полем не хранится. Библиотека берёт его из длины массива.
- `enum` Swift отклонит ответ с неизвестным значением. Если прошивка может добавить новые значения, используйте структуру `WireEnum`, как `WifiOperation` в [Wifi.swift](Sources/SATCatalog/Wifi.swift).
- **Пропущенное в списке поле компилятор не заметит.** Проверяйте каждую новую структуру на байтах от прошивки, как в примере ниже.

```swift
var reader = WireReader([1, 0x41, 0, 0, 0, 0, 0, 0, 1, 1, 1, 0xE0, 0x01, 0, 0, 0xAC, 0x41])
let schedule = try reader.read(Schedule.self)
try reader.finish()		// Лишних байтов нет
assert(schedule.name == "A" && schedule.points[0].minute == 480 && schedule.points[0].temperature == 21.5)
```

## Новая команда

Нужны группа, номер и типы запроса и ответа. Саму библиотеку менять не нужно. `NoData` означает, что запроса или ответа нет.

```swift
enum HeatingCommands {
	static let group = SATGroup(rawValue: 40)	// Условный адрес

	static let readSchedule = Command<UInt8, Schedule>(group, 1)
	static let writeSchedule = Command<Schedule, NoData>(group, 2)
	static let boost = Command<NoData, NoData>(group, 3)
}

func startHeating(_ device: SATClient) async throws {
	var schedule = try await device.commands.invoke(HeatingCommands.readSchedule, 0).response
	schedule.mode = .heating
	let result = try await device.commands.invoke(HeatingCommands.writeSchedule, schedule)
	if result.isOK { _ = try await device.commands.invoke(HeatingCommands.boost) }
}
```

Где хранить описания и что в них писать — в [правилах каталога](CATALOG.md). Изоляция `MainActor` по умолчанию, как в новых проектах Xcode 26, им не мешает.

## Обработка ошибок

```swift
do {
	try await device.settings.write(48, to: TimeSettings.sntpInterval)
} catch let error as SATError {
	switch error {
	case .access(let failure): print("Устройство отказало: \(failure.result)")	// Здесь .rejected: допустимо 1…24
	case .refused(let refusal): print("Запрос не принят: \(refusal)")
	case .timeout, .sendFailed, .connectionLost, .notConnected: print("Нет связи")
	case .invalidRequest(let reason), .invalidResponse(let reason): print("Ошибка в описании типов: \(reason)")
	}
	if error.isOutcomeUnknown { print("Запрос мог выполниться: перечитать состояние") }
}
```

| Ошибка | Что произошло | Мог ли запрос выполниться |
| --- | --- | --- |
| `.access` | Отказал владелец данных или не хватило прав | Нет |
| `.refused` | Устройство не приняло сообщение целиком. `.malformed` обычно означает неверный тип | Нет |
| `.invalidRequest` | Запрос не удалось сформировать, он не отправлен | Нет |
| `.notConnected` | Соединения уже не было, запрос не отправлен | Нет |
| `.timeout` | Ответа нет за отведённое время | **Да** |
| `.sendFailed` | Транспорт не смог отправить | **Да** |
| `.connectionLost` | Соединение пропало до ответа | **Да** |
| `.invalidResponse` | Ответ не соответствует формату или ожидаемому типу | **Да** |
| `CancellationError` | Вы отменили задачу | **Да** |

Отказ команды — не ошибка, а результат `.failed`.

**Повторы.** Библиотека никогда не повторяет запросы сама. Чтение можно повторить. После записи или команды сначала прочитайте состояние: действие могло выполниться.

**Причина.** В `.invalidRequest` и `.invalidResponse` лежит `WireError` либо ошибка вашего собственного `WireCodable`.

**Срок ожидания.** По умолчанию 30 с на один запрос, включая отправку. У `readGroup` и `describeGroup` срок отсчитывается заново для каждой страницы. Меньше 20 с задавать не стоит: устройство обслуживает все телефоны по очереди, и короткий запрос может ждать чужого сканирования. Срок меняется в `SATClient(transport:timeout:)` и у каждого `invoke`. Опоздавший ответ отбрасывается и не попадает к следующему запросу. Время ожидания в очереди самой библиотеки в срок не входит.

**Отмена.** Вызов, который ещё ждёт очереди, отменяется без следа. Если передача уже началась, устройство могло получить запрос и выполнить его. После отмены записи или команды прочитайте состояние.

## Тесты приложения

```swift
import SATProtocolTesting

let transport = TestTransport { request in
	// Ответ на Read time / 9: 12 часов
	request[4...] == [1, 5, 3, 9] ? [0x0B, 0, request[2], request[3], 1, 0x85, 0, 12, 0, 0, 0] : nil
}
let hours = try await SATClient(transport: transport).settings.read(TimeSettings.sntpInterval)
assert(hours == 12)
```

Сверка описаний с настоящим устройством — в [правилах каталога](CATALOG.md#проверка).

`deliver` отправляет сообщение от устройства в любой момент, `disconnect` обрывает соединение.

## Устройство библиотеки

| Каталог `Sources/SATProtocol` | Содержание | Соответствие в прошивке |
| --- | --- | --- |
| `Serialization` | `WireReader`, `WireWriter`, `WireStructure`, `WireEnum`, `SATValue` | `common/serialization` |
| `ApplicationProtocol` | `SATClient`, заголовок, общие операции, ошибки | `common/application_protocol` |
| `Settings`, `Parameters`, `Errors`, `Commands` | Операции и метаданные подсистем | Access-классы и `*_serialization.h` |
| `Transport` | Протокол `MessageTransport` | — |

### Эталонные сообщения

Проверка совместимости построена на сообщениях, которые записала сама C++-реализация: [application_protocol.json](Tests/SATProtocolTests/Vectors/application_protocol.json). Файл не зависит от Swift. Он подходит для библиотек на Kotlin и TypeScript и для имитатора устройства.

| Поле | Содержание |
| --- | --- |
| `serialization` | 30 отдельных значений: имя, тип, байты |
| `exchanges` | 142 обмена: имя, пояснение, запрос, ответ. Есть все операции и команды Wi-Fi и времени |

- `RequestID` равен `0x1234`. У страниц одной группы (`*.page1`, `*.page2`…) номера идут подряд с 1.
- Каждый обмен проверяется отдельно, вместе идут только страницы одной группы.
- Объекты групп 200…220 существуют только в этой проверке. Ожидаемые значения по имени обмена записаны в [CompatibilityTests.swift](Tests/SATProtocolTests/CompatibilityTests.swift).

Фрагменты BLE и реклама описаны отдельно, в [gatt.vectors.json](Tests/SATBluetoothTests/Vectors/gatt.vectors.json).

В репозитории прошивки эталон обновляет программа из `verification/protocol_vectors`. Там же описан запуск тестов с живой C++-реализацией и с платой.

```sh
swift test
```

### Что проверено

2026-12-26, коммит `74d8b96` с незакоммиченными изменениями рабочего дерева. Windows 11, Swift 6.4.4.

- 47 тестов `SATProtocolTests` и 50 тестов `SATBluetoothTests` прошли. Все 26 операций, 142 обмена и 30 значений совпали с C++ побайтно в обе стороны.
- Шесть из этих тестов обмениваются сообщениями с C++-реализацией, собранной для ПК.
- Ещё один сверяет `SATCatalog` и описание RGB Light из `SATProducts` с платой по BLE через адаптер Windows. Расхождений нет ни на ESP32-S3, ни на ESP32-C3. Проверены 15 настроек, 5 параметров, 11 команд и 18 диагностических точек. Тест только читает, версию прошивки платы он не определяет.
- Пакет собирается в режиме языка Swift 5, его и задаёт `swift-tools-version: 5.9`. Модули `SATProtocol`, `SATCatalog`, `SATProducts` и `SATProtocolTesting` собираются без ошибок и в режиме Swift 6.
- `SATBluetooth` в режиме Swift 6 с имитацией CoreBluetooth не собирается: компилятор отклоняет передачу массива `[CBService]` в `peripheral(_:didModifyServices:)`. Приложению в режиме Swift 6 это не мешает: пакет собирается в своём режиме. Исправить нужно до перевода самого пакета на Swift 6.
- Модуль `SATBluetooth` проверен [отдельно](BLUETOOTH.md#что-проверено).
- Примеры этого файла компилируются. Примеры с байтами дополнительно выполнены.

Не проверено: сборка в Xcode, в том числе самым старым из поддерживаемых компиляторов (5.9), запуск тестов на iOS, работа на iPhone и обмен с устройством через CoreBluetooth. Тесты с внешним процессом на iOS не собираются намеренно: там нет `Process`.
