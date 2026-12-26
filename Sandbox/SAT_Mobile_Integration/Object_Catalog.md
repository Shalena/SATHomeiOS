# Каталог объектов ESP32

Реестр на указанном в [README](README.md) коммите. В штатных DEV и RELEASE зарегистрированы 9 настроек времени с внешним доступом от `service`, 13 внутренних настроек Wi-Fi, 16 рабочих точек Error и 9 команд Wi-Fi. В DEV дополнительно зарегистрированы 3 синтетические точки Error для консольной проверки. Перечисление через Access учитывает права клиента. Сетевого подключения к этим реестрам в текущей версии нет.

| Реестр | Группы, видимые через Access |
| --- | --- |
| Settings | `time (3)` начиная с `service`. На `open` и `guest` пусто. |
| Parameters | Пусто на любом уровне. |
| Error | `wifi (1)`, `settings (2)`, `time (3)`, `bluetooth (4)` на всех уровнях. Только DEV также даёт 254 и 255. |
| Commands | `wifi (1)` и `time (3)` начиная с `service`. Для `service`: Wi-Fi 1, 5, 8 и время 1. Для `owner` все. |

## Settings — time (3)

Для всех девяти настроек права чтения и записи — `service (2)` и выше. Сохранение асинхронное (`immediate`), `persistent = true`. У приоритетов общий диапазон 0…255, шаг 1, единица `none`. Ноль исключает источник из автоматического выбора. Большее число означает более высокий приоритет. Политика оценивает зарегистрированные и доступные источники. Наличие настройки приоритета не означает наличие соответствующего источника в ESP32.

| ID | Символьное имя | Назначение | Тип / вид | Единица | Допустимые значения и значение по умолчанию |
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

`manual` допускает предложения источника ручного типа, `automatic` использует политику нескольких источников. Настройки режима и приоритетов меняют политику, текущие часы обновляет только успешное принятие значения времени. В ESP32 есть SNTP, а ручной источник DEV относится к консоли. В этой сборке нет регистрации RTC, GPS, телефона или Coordinator как источника времени. Прочитанный через Settings пустой `server` означает, что задача использует встроенный `ntp.satsys.com.ua`. Чтение Access возвращает текущее значение строки до её NUL включительно. Изменения сервера и интервала будят задачу SNTP, синхронизация зависит от состояния сети и результата обращения.

## Settings — wifi (1), внутренние поля

Все строки ниже имеют `read_access = write_access = internal (255)`, единицы отсутствуют, политика сохранения `immediate`. Access не перечисляет их, прямое чтение, запись и описание возвращают `denied` даже для `owner`. Клиент работает с составными операциями WifiManager. Таблица содержит определения полей без сохранённых значений.

| ID | Имя в `WifiSettingId` | Назначение | Тип / вид | Ёмкость или правила владельца |
| ---: | --- | --- | --- | --- |
| 1 | `ssid0` | SSID слота 0 | `string` / `plain` | 33 байта с NUL |
| 2 | `password0` | Пароль слота 0 | `string` / `plain` | 65 байт с NUL |
| 3 | `ssid1` | SSID слота 1 | `string` / `plain` | 33 байта с NUL |
| 4 | `password1` | Пароль слота 1 | `string` / `plain` | 65 байт с NUL |
| 5 | `ssid2` | SSID слота 2 | `string` / `plain` | 33 байта с NUL |
| 6 | `password2` | Пароль слота 2 | `string` / `plain` | 65 байт с NUL |
| 7 | `ssid3` | SSID слота 3 | `string` / `plain` | 33 байта с NUL |
| 8 | `password3` | Пароль слота 3 | `string` / `plain` | 65 байт с NUL |
| 9 | `ip_mode` | Режим общей IP-политики | `uint8` / `enumeration` | DHCP = 0, static IP = 1. Исходное значение 0. |
| 10 | `ip` | Сохранённый статический IPv4 STA | `uint32` / `plain` | Исходное значение 0, правила составной IP-конфигурации. |
| 11 | `netmask` | Маска сети | `uint32` / `plain` | Исходное значение 0, правила составной IP-конфигурации. |
| 12 | `gateway` | Шлюз | `uint32` / `plain` | Исходное значение 0, правила составной IP-конфигурации. |
| 13 | `dns` | Основной DNS | `uint32` / `plain` | Исходное значение 0, правила составной IP-конфигурации. |

Исходно строки пусты. Правила допустимых учётных данных и валидацию IP всей конфигурации см. в [WifiManager API](WifiManager_API.md). Для открытой сети владелец может сохранить пустой пароль.

## Parameters

Рабочих регистраций нет. Тестовые приложения из `verification/` и [синтетические данные имитатора](examples/parameters.synthetic.json) не входят в реестр ESP32.

## Error — рабочие точки

Каждая строка описывает выход `ErrorInfo` с четырьмя `uint8_t`. Единицы отсутствуют. Все точки доступны для чтения при `open (0)` и выше. Возможен `ok (0)` в поле `state` у каждой строки. Остальные перечисленные состояния принадлежат конкретному владельцу.

| Группа | Source | Символьное имя | `ErrorType` | Назначение и активные состояния |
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

Точки RTC в общем `rtc_clock.cpp` имеют адреса `time / 3…5`. Этот файл не входит в компоненты текущей ESP32-прошивки, поэтому указанные адреса не перечисляются и возвращают `not_found`.

### Error — только профиль DEV

В `Golosock_lib/platform/esp32/dev_console/error_commands.cpp` зарегистрированы синтетические `first (254 / 1, type = 0)`, `second (254 / 2, type = 7)`, `third (255 / 1, type = 7)`. Формат `ErrorInfo` и открытый доступ общие. Состояния изменяются тестовой консольной логикой и не выражают состояние оборудования. Эти точки отсутствуют в RELEASE.

## Commands — wifi (1)

Поля и ограничения приведены для каждой строки в [WifiManager API](WifiManager_API.md). Типы состоят из полей фиксированной ширины, их сериализованный вид описан в [спецификации протокола](../docs/SAT_Sys_Experience_Protocol_Serialization_Research_2026-12-24.md#124-команды-wi-fi). `int32_t` в ответе `connect` содержит код `esp_err_t`. Единиц измерения на уровне команды нет, для отдельных полей, например RSSI, они указаны в описании.

| ID | Имя в `WifiCommandId` | Назначение | Request → Response | Доступ | Ключевая особенность |
| ---: | --- | --- | --- | --- | --- |
| 1 | `status` | Состояние STA | — → `WifiStatusResponse` | `service` | Ассоциация, IP и готовность представлены отдельно. |
| 2 | `scan` | Поиск AP | — → `WifiScanResponse` | `owner` | До 16 записей, `total` может быть больше. |
| 3 | `connect` | Начать подключение | `uint8_t` → `int32_t` | `owner` | Индекс 0…3, ассоциация асинхронная. |
| 4 | `disconnect` | Завершить соединение/отменить попытку | — → — | `owner` | Успех после готовности STA к новой попытке. |
| 5 | `read_profile` | Прочитать слот профиля | `uint8_t` → `WifiProfileResponse` | `service` | Индекс 0…3, выдаёт SSID при `ok`. |
| 6 | `add_profile` | Занять свободный слот | `WifiAddProfileRequest` → `WifiAddProfileResponse` | `owner` | Возвращает индекс при `added`, сохранение асинхронное. |
| 7 | `remove_profile` | Очистить слот профиля | `uint8_t` → `ProfileResult` | `owner` | Индекс 0…3, остальные слоты и текущая ассоциация не меняются. |
| 8 | `read_ip_config` | Прочитать общую IP-политику | — → `WifiIpConfig` | `service` | Конфигурация одна для всех профилей. |
| 9 | `set_ip_config` | Изменить общую IP-политику | `WifiIpConfig` → `WifiIpUpdateResponse` | `owner` | Отдельный исход принятия и применения. |

## Commands — time (3)

Добавлены после указанного в README коммита. Подробности — в [Time API](Time_API.md).

| ID | Имя в `TimeCommandId` | Назначение | Request → Response | Доступ |
| ---: | --- | --- | --- | --- |
| 1 | `read_utc` | Текущее время UTC | — → `int64` | `service` |
| 2 | `set_utc` | Ручная установка UTC | `int64` → — | `owner` |

Трассировка реестров — `main/idf_component.yml`; `Golosock_lib/common/{system/CMakeLists.txt,time/time_service.cpp,sntp/ntp_clock.cpp,settings/settings_service.cpp}`; `Golosock_lib/platform/esp32/{system_port/CMakeLists.txt,settings/settings_storage_platform.cpp,wifi_manager/wifi_settings.cpp,wifi_manager/wifi_manager.cpp,wifi_manager/wifi_manager_commands.cpp,ntp_clock/CMakeLists.txt,bluetooth_manager/bluetooth_manager.cpp,gatt_transport/gatt_transport.cpp}`.
