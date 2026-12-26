# Объекты устройства

**Последнее содержательное изменение:** 2026-12-26

**Изменение** — документ перенесён в пакет `SATProtocol` и описывает общие объекты всех изделий. Объекты RGB Light вынесены в [его описание](RGB_Light.md).

В Swift эти объекты объявлены в модуле `SATCatalog`, объекты отдельных изделий — в `SATProducts`. Здесь собраны пределы, значения по умолчанию и смысл. Если документ и устройство расходятся, верить устройству: метаданные сообщает `describe`.

Состав одинаков в DEV и RELEASE: 9 настроек времени, 5 параметров времени, 16 точек Error, 9 команд Wi-Fi и 2 команды времени. Изделие добавляет к ним свои.

| Подсистема | Группы, видимые клиенту |
| --- | --- |
| Settings | `time (3)` начиная с `service` |
| Parameters | `time (3)` начиная с `service` |
| Error | `wifi (1)`, `settings (2)`, `time (3)`, `bluetooth (4)` на всех уровнях. В DEV ещё 254 и 255 |
| Commands | `wifi (1)` и `time (3)` начиная с `service`. Для `service` это Wi-Fi 1, 5, 8 и время 1, для `owner` — все |

## Settings — time (3)

Для всех девяти настроек права чтения и записи — `service (2)` и выше. Сохранение асинхронное (`immediate`), `persistent = true`. У приоритетов общий диапазон 0…255, шаг 1, единица `none`. Ноль исключает источник из автоматического выбора. Большее число означает более высокий приоритет. Политика оценивает зарегистрированные и доступные источники. Наличие настройки приоритета не означает наличие соответствующего источника в ESP32.

| ID | Имя в прошивке | Назначение | Тип / вид | Единица | Допустимые значения и значение по умолчанию |
| ---: | --- | --- | --- | --- | --- |
| 1 | `TimeSettingId::mode` | Режим арбитража времени | `uint8` / `enumeration` | — | `manual = 0`, `automatic = 1`. По умолчанию 1. |
| 2 | `TimeSettingId::priority_other` | Приоритет прочих источников | `uint8` / `numeric` | `none` | 0…255, по умолчанию 0. |
| 3 | `TimeSettingId::priority_sntp` | Приоритет SNTP | `uint8` / `numeric` | `none` | 0…255, по умолчанию 3. |
| 4 | `TimeSettingId::priority_phone` | Приоритет телефона при наличии источника | `uint8` / `numeric` | `none` | 0…255, по умолчанию 2. |
| 5 | `TimeSettingId::priority_coordinator` | Приоритет Coordinator при наличии источника | `uint8` / `numeric` | `none` | 0…255, по умолчанию 4. |
| 6 | `TimeSettingId::priority_gps` | Приоритет GPS при наличии источника | `uint8` / `numeric` | `none` | 0…255, по умолчанию 5. |
| 7 | `TimeSettingId::priority_rtc` | Приоритет RTC при наличии источника | `uint8` / `numeric` | `none` | 0…255, по умолчанию 1. |
| 8 | `ntp::SettingId::server` | Адрес сервера SNTP | `string` / `plain` | — | До 253 байт до NUL, ёмкость 254, по умолчанию пустая строка. |
| 9 | `ntp::SettingId::interval` | Штатный интервал SNTP | `uint32` / `numeric` | `hour (5)` | 1…24, шаг 1, по умолчанию 12. |

`manual` допускает предложения источника ручного типа, `automatic` использует политику нескольких источников. Настройки режима и приоритетов меняют политику, текущие часы обновляет только успешное принятие значения времени. В ESP32 есть SNTP, а ручной источник DEV относится к консоли. В этой сборке нет регистрации RTC, GPS, телефона или Coordinator как источника времени. Прочитанный через Settings пустой `server` означает, что задача использует встроенный `ntp.satsys.com.ua`. Изменения сервера и интервала будят задачу SNTP, синхронизация зависит от состояния сети и результата обращения.

## Settings — wifi (1)

Профили и IP-конфигурация Wi-Fi хранятся в 13 внутренних настройках с ID 1…13. Их нет в списках, а прямое обращение даёт `denied` даже владельцу. Приложение работает с ними только через [команды](WifiManager_API.md).

## Parameters — time (3)

Пять параметров показывают время, его достоверность, источник и моменты синхронизации. Они описаны в [Time API](Time_API.md#параметры).

## Error — рабочие точки

Все точки доступны любому клиенту. Кроме перечисленных состояний у каждой точки бывает `ok (0)`. Смысл типов и состояний — в [модели устройства](Device_Model.md#error).

| Группа | Source | Имя в прошивке | `ErrorType` | Назначение и активные состояния |
| --- | ---: | --- | --- | --- |
| `wifi (1)` | 1 | `WifiErrorSource::init` | `initialization (1)` | Запуск STA и границы STOP/START. `failed`, `timeout`. |
| `wifi (1)` | 2 | `WifiErrorSource::profiles_storage` | `storage (2)` | Повреждённые/нечитаемые данные профилей при загрузке, состояние первого неисправного слота. `invalid_data`, `read_failed`. |
| `wifi (1)` | 3 | `WifiErrorSource::ip_storage` | `storage (2)` | Чтение и целостность сохранённой составной IP-политики. `invalid_data`, `read_failed`. |
| `wifi (1)` | 4 | `WifiErrorSource::ip_apply` | `configuration (3)` | Применение IP-политики к STA. `apply_failed`. |
| `wifi (1)` | 5 | `WifiErrorSource::connection` | `connection (4)` | Запуск или результат попытки подключения и потеря ассоциации. `request_failed`, `read_failed`, `failed`, `timeout`, `disconnected`. |
| `wifi (1)` | 6 | `WifiErrorSource::scan` | `operation (5)` | Результат сканирования, дошедшего до драйвера. `failed`, `timeout`. |
| `settings (2)` | 1 | `SettingsErrorSource::load` | `storage (2)` | Как минимум одна ошибка первоначальной загрузки при доступном хранилище. `failed`. |
| `settings (2)` | 2 | `SettingsErrorSource::store` | `storage (2)` | Ошибка асинхронного сохранения Settings. `write_failed`. |
| `settings (2)` | 3 | `SettingsErrorSource::flash_init` | `storage (2)` | Ошибка инициализации NVS, значения работают в RAM. `failed`. |
| `time (3)` | 1 | `ntp::Source::init` | `initialization (1)` | Задача SNTP не запустилась. `failed`. |
| `time (3)` | 2 | `ntp::Source::synchronization` | `operation (5)` | Состояние SNTP. `name_resolution_failed`, `socket_failed`, `write_failed`, `timeout`, `read_failed`, `invalid_data`, `unsynchronized`, `rate_limited`, `access_denied`, `access_restricted`, `request_failed`. |
| `bluetooth (4)` | 1 | `BluetoothErrorSource::init` | `initialization (1)` | Инициализация Bluetooth/NimBLE. `failed`. |
| `bluetooth (4)` | 2 | `BluetoothErrorSource::host` | `operation (5)` | Состояние синхронизации NimBLE Host. `unsynchronized`. |
| `bluetooth (4)` | 3 | `BluetoothErrorSource::advertising` | `operation (5)` | Управление рекламой BLE. `request_failed`. |
| `bluetooth (4)` | 4 | `BluetoothErrorSource::disconnect` | `operation (5)` | Запрос завершения BLE-соединения. `request_failed`. |
| `bluetooth (4)` | 5 | `GattTransportErrorSource::unavailable` | `operation (5)` | Транспорт недоступен до перезапуска прошивки, например при отказе таймера или исчерпании ID каналов. `failed`. |

Адреса `time / 3…5` заняты точками часов RTC. На нынешних платах ESP32 их нет, чтение даёт `not_found`.

### Error — только профиль DEV

Точки `254 / 1`, `254 / 2` и `255 / 1` нужны для проверки консоли. Их состояния ничего не говорят об устройстве, а тип может быть вне общего словаря. В RELEASE их нет.

## Commands

| Группа | Команды | Описание |
| --- | --- | --- |
| `wifi (1)` | 9: состояние, сканирование, подключение, отключение, профили, IP-конфигурация | [WifiManager API](WifiManager_API.md) |
| `time (3)` | 2: чтение и ручная установка UTC | [Time API](Time_API.md) |
