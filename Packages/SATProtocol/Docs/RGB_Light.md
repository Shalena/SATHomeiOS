# RGB Light — описание изделия для приложения

**Последнее содержательное изменение:** 2026-12-26

**Изменение** — таблица скорости обновлена после исправления `0x80` на C3, описаны методика измерения и зависимость от интервала соединения.

RGB Light — первое тестовое изделие SAT: один RGB-светодиод на плате ESP32-S3-DevKitC-1 или ESP32-C3-DevKitM-1. Приложение включает его, выбирает цвет и яркость, сохраняет состояние по умолчанию и показывает время устройства. Своих BLE-характеристик и команд у изделия нет: всё работает через общие операции [`SATProtocol`](../README.md).

Адреса и типы объявлены в модуле `SATProducts`, файл [RGBLight.swift](../Sources/SATProducts/RGBLight.swift). Копировать их в приложение не нужно.

## Как узнать изделие

| Поле рекламы | Значение |
| --- | --- |
| Сервис | `aeb0b7b8-a70d-4e4e-a309-978294303e12`, общий для устройств SAT |
| Product ID | `0xFC01`: класс 63 (тестовые изделия), модель 1 |
| Serial Number | `0xFF000001` у платы S3, `0xFF000002` у C3 |
| Имя | `SATlight`. Только для показа: искать по нему нельзя |

Изделие определяет Product ID: `device.advertisement?.productID == RGBLight.productID`. [Состав рекламы](GATT_Transport.md#обнаружение)

Обмен работает в прошивках DEV и RELEASE. Авторизации ещё нет, поэтому управлять может любой телефон рядом.

## Объекты

Подсистема Settings, группа `light_test = 250` (`FA`).

| ID | В Swift, `RGBLightSettings` | Тип | Допустимые значения | Заводское | Хранение |
| ---: | --- | --- | --- | --- | --- |
| 1 | `isOn` | `boolean` | `00` выключен, `01` включён | Как `startupIsOn` | Только RAM |
| 2 | `color` | `uint32` | `0xRRGGBB`, 0…`0xFFFFFF` | Как `startupColor` | Только RAM |
| 3 | `brightness` | `uint8`, `percent` | 0…100 | Как `startupBrightness` | Только RAM |
| 4 | `startupIsOn` | `boolean` | Как у 1 | Выключен | Flash |
| 5 | `startupColor` | `uint32` | Как у 2 | `0xFFFFFF`, белый | Flash |
| 6 | `startupBrightness` | `uint8`, `percent` | Как у 3 | 50 | Flash |

Все шесть можно читать и записывать, начиная с уровня `service`. Сейчас каждый клиент получает `owner`. В прошивке ID 1 и 4 называются `power` и `startup_power`.

Подсистема Error, та же группа:

| Source | В Swift, `RGBLightErrors` | Смысл | Состояния |
| ---: | --- | --- | --- |
| 1 | `initialization` | Драйвер светодиода не запустился. Настройки работают, но света нет | `failed` |
| 2 | `output` | Последний цвет не передан светодиоду. Следующая запись попробует снова | `write_failed` |

## Поведение

**Текущее состояние — ID 1…3.** Запись сразу меняет свет и никогда не пишет во Flash, поэтому менять цвет можно сколько угодно.

- Три значения независимы. Цвет и яркость можно выбрать при выключенном свете: он не включится, а при включении покажет выбранное.
- Яркость 0 гасит светодиод, но `isOn` остаётся `true`.
- Яркость линейно умножает каждую составляющую цвета. Гамма-коррекции нет.
- Значение вне диапазона отклоняется с результатом `05`, байт кроме `00` и `01` для `isOn` — с `85`. Состояние при этом не меняется.

**Состояние по умолчанию — ID 4…6.** Устройство один раз копирует его в ID 1…3 при запуске. Запись в 4…6 текущий свет не меняет, управление через 1…3 не меняет состояние по умолчанию.

### Кнопка «Сохранить по умолчанию»

1. Дождаться ответа на последнее изменение цвета или яркости.
2. Прочитать 1…3 одним `ReadMany`.
3. Записать прочитанное в 4…6 одним `WriteMany`.
4. Проверить результат каждой записи.

Сохранять только по нажатию кнопки, не при каждом движении ползунка: это запись во Flash. Ответ `00` означает, что значения приняты, а сама запись идёт следом. Питание стоит отключать не раньше чем через секунду. Ошибку записи во Flash показывает `SettingsErrors.store`.

### Плавное управление

Пока палец двигается, отправлять только самое новое значение и только после ответа на предыдущий запрос. Промежуточные значения пропускать, последнее отправить обязательно. Очередь цветов копить нельзя: свет начнёт отставать от пальца.

#### Какой скорости ждать

Измерено с Bluetooth компьютера на Windows при интервале соединения 15 мс. С iPhone измерений ещё нет.

| Прошивка | Wi-Fi | S3, изменений в секунду | C3, изменений в секунду | Ответ, медиана |
| --- | --- | ---: | ---: | ---: |
| DEV | Отключён | 32 | 31 | 30 мс |
| DEV | Подключён | 28 | 27 | 30–31 мс |
| RELEASE | Отключён | 32 | 32 | 30 мс |
| RELEASE | Подключён | 29 | 28 | 30–31 мс |

Последний цвет во всех замерах совпал с отправленным. При подключённом Wi-Fi отдельные ответы шли до 0,2 с. Сканирование Wi-Fi останавливает ответы примерно на 5 с.

Как измеряли:

- Каждый запрос — один `Write` настройки `color`. `WriteMany` трёх настроек тоже помещается в один фрагмент, поэтому заметной разницы не ожидается, но отдельно её не измеряли.
- «Палец» менял цвет 60 раз в секунду. Следующий запрос уходил сразу после ответа, с самым новым цветом.
- Окно — 6 с. Считались только изменения с ответом `00`, их число делилось на время от первого запроса до последнего ответа.
- Время ответа — от начала записи запроса до получения целого ответа, вместе с повторами после `0x80`.
- Интервал 15 мс запросил сам компьютер.

**Скорость ограничивает интервал соединения, а не плата.** Одно изменение занимает два интервала, обработка на плате — меньше 1 мс. Предел равен `1000 / (2 × интервал в мс)`: около 33 в секунду при 15 мс и около 16 при 30 мс. Второе число — расчёт. [Кто выбирает интервал](GATT_Transport.md#интервал-соединения)

Сам интервал iOS приложению не показывает. Его можно оценить по медиане времени ответа при выключенном Wi-Fi: она примерно равна двум интервалам. Около 30 мс означает интервал 15 мс, около 60 мс — 30 мс.

Чтобы сравнить iPhone с таблицей, отправляйте следующее значение сразу после ответа, без ограничения частоты в приложении. Ограничение 10 раз в секунду покажет 10 на любой плате.

### Несколько телефонов

Устройство не сообщает об изменениях. Если светом управляет второй телефон, первый узнает об этом только при чтении. На открытом экране достаточно читать 1…3 раз в 1–2 секунды и не чаще. После подключения состояние нужно прочитать заново.

## Другие объекты

Своих параметров у RGB Light нет. Экран времени и подключение Wi-Fi строятся на общих объектах из `SATCatalog`, одинаковых у всех изделий:

- время, его источник, синхронизация и ручная установка — [Time API](Time_API.md);
- Wi-Fi — [сценарии экрана](WifiManager_Scenarios.md). После перезапуска устройство само к Wi-Fi не подключается;
- остальное — в [каталоге объектов](Object_Catalog.md).

## Код на Swift

Это пример кода приложения. Он использует только операции библиотеки и описание изделия из `SATProducts`.

```swift
import SATCatalog
import SATProducts
import SATProtocol

struct LightState: Equatable {
	var isOn: Bool
	var color: UInt32
	var brightness: UInt8
}

struct LightRefusal: Error {
	let results: [AccessResult]
}

func readLight(_ device: SATClient) async throws -> LightState {
	let records = try await device.settings.readMany([RGBLightSettings.isOn.address, RGBLightSettings.color.address, RGBLightSettings.brightness.address])
	return LightState(isOn: try records[0].get(), color: try records[1].get(), brightness: try records[2].get())
}

/// The button «Сохранить по умолчанию».
func saveLightAsDefault(_ device: SATClient) async throws {
	let state = try await readLight(device)
	let results = try await device.settings.writeMany([
		SettingWrite(RGBLightSettings.startupIsOn, state.isOn),
		SettingWrite(RGBLightSettings.startupColor, state.color),
		SettingWrite(RGBLightSettings.startupBrightness, state.brightness),
	])
	guard results.allSatisfy({ $0 == .ok }) else { throw LightRefusal(results: results) }
}

/// Sends the newest values and skips those that are already out of date.
@MainActor final class LightControl {
	private let device: SATClient
	private let onError: (Error) -> Void
	private var newest: [ObjectAddress: SettingWrite] = [:]
	private var sending: Task<Void, Never>?

	/// After an error read the state again: it is unknown whether the write has been done.
	init(_ device: SATClient, onError: @escaping (Error) -> Void) {
		self.device = device
		self.onError = onError
	}

	/// Call it at every movement of the finger.
	func set<Value>(_ key: SettingKey<Value>, _ value: Value) {
		guard let write = try? SettingWrite(key, value) else { return }
		newest[key.address] = write
		if sending == nil { sending = Task { await send() } }
	}

	/// Returns when everything has been sent. Call it before `saveLightAsDefault`.
	func finish() async {
		await sending?.value
	}

	private func send() async {
		defer { sending = nil }
		while !newest.isEmpty {
			let writes = Array(newest.values)
			newest = [:]
			do {
				let results = try await device.settings.writeMany(writes)
				guard results.allSatisfy({ $0 == .ok }) else { throw LightRefusal(results: results) }
			} catch {
				newest = [:]
				onError(error)
			}
		}
	}
}
```

Использование:

```swift
let control = LightControl(device) { print("Свет: \($0)") }
control.set(RGBLightSettings.isOn, true)
control.set(RGBLightSettings.color, 0xFF8000)	// Оранжевый
await control.finish()
try await saveLightAsDefault(device)

let time = try await device.parameters.readGroup(.time)
if try time.get(TimeParameters.isValid) == true, let utc = try time.get(TimeParameters.utc), let sync = try time.get(TimeParameters.lastSync) {
	print("Время \(utc), синхронизация \(utc - sync) с назад")
}

try await device.settings.write(.manual, to: TimeSettings.mode)
let isSet = try await device.commands.invoke(TimeCommands.setUTC, 1_782_000_000).isOK
```

## Примеры сообщений

Байты взяты из обмена с платой S3. Сообщения времени — в [Time API](Time_API.md#примеры). Поля разделены двойными пробелами: `Length`, `RequestID`, `Subsystem` с `Operation`, затем тело. `RequestID` может быть любым. Заголовок фрагмента BLE не показан, его добавляет [транспорт](GATT_Transport.md#фрагменты-и-ограничения).

| Сообщение | Байты |
| --- | --- |
| Включить, красный, 20 % | `15 00  0D 00  01 09  FA 01 01 01  FA 02 07 00 00 FF 00  FA 03 03 14` |
| Все три записи приняты | `0A 00  0D 00  01 89  00  00  00  00` |
| Прочитать 1…3 | `0C 00  0E 00  01 06  FA 01  FA 02  FA 03` |
| Включён, красный, 20 % | `13 00  0E 00  01 86  00  00 01 01  00 07 00 00 FF 00  00 03 14` |
| Яркость 5 % | `09 00  15 00  01 08  FA 03  05` |
| Принято | `07 00  15 00  01 88  00` |
| Яркость 101 % | `09 00  1D 00  01 08  FA 03  65` |
| Отклонено | `07 00  1D 00  01 88  05` |
| Сохранить: включён, `0x123456`, 30 % | `15 00  22 00  01 09  FA 04 01 01  FA 05 07 56 34 12 00  FA 06 03 1E` |
| Приняты все три | `0A 00  22 00  01 89  00  00  00  00` |

Цвет передаётся младшим байтом вперёд: `0x123456` — это `56 34 12 00`, то есть синий, зелёный, красный и ноль.

## Проверка приложения

1. Включить свет, сменить цвет и яркость. Погасить, выбрать другой цвет, включить: свет сразу нового цвета.
2. Быстро водить пальцем по палитре. После остановки цвет на плате совпадает с выбранным.
3. Сменить цвет без сохранения и перезапустить плату. Она запускается с прежним состоянием по умолчанию.
4. Нажать «Сохранить по умолчанию», через секунду перезапустить. Плата запускается с сохранённым.
5. До подключения Wi-Fi экран времени показывает «не установлено». После подключения появляются время и источник SNTP.
6. Установить время вручную, затем вернуть автоматический режим. Источник снова SNTP, `last_sync` новее, чем `last_measurement`.
7. Разорвать связь во время движения пальца. После подключения приложение показывает состояние, прочитанное с устройства.
