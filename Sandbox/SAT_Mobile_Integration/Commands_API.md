# Commands — вызов функции владельца

`sat::CommandAccess` находит зарегистрированную функцию по `Group + ID`, проверяет полномочия и соответствие аргументов сигнатуре. Код владельца исполняется синхронно в задаче вызывающего. Сама операция может завершаться позднее, например после получения события ассоциации Wi-Fi.

## Публичные сигнатуры

Из `Golosock_lib/common/commands/command_access.h`, пространство имён `sat`. Enum-варианты принимают ID с базовым типом `uint8_t`.

```cpp
class CommandAccess
{
public:

	using Result = AccessResult;

	struct Info
	{
		std::size_t	request_size;
		std::size_t	response_size;
	};

	struct DescribeItem
	{
		Group	group;
		uint8_t	id;
		Info	info;
	};

	using DescribeVisitor = etl::delegate<bool(const DescribeItem&)>;

	CommandAccess() = delete;

	static Result invoke(Group group, uint8_t id, AccessLevel client, const void* request, std::size_t request_size, void* response, std::size_t response_size) noexcept;

	static Result invoke_serialized(Group group, uint8_t id, AccessLevel client, serialization::Reader& request, serialization::Writer& response) noexcept;

	static Result describe(Group group, uint8_t id, AccessLevel client, Info& info) noexcept;

	template<typename Id, typename = detail::EnableCommandEnumId<Id>>
	static Result invoke(Group group, Id id, AccessLevel client, const void* request, std::size_t request_size, void* response, std::size_t response_size) noexcept;

	template<typename Id, typename = detail::EnableCommandEnumId<Id>>
	static Result invoke_serialized(Group group, Id id, AccessLevel client, serialization::Reader& request, serialization::Writer& response) noexcept;

	template<typename Id, typename = detail::EnableCommandEnumId<Id>>
	static Result describe(Group group, Id id, AccessLevel client, Info& info) noexcept;

	static bool describe_group(Group group, AccessLevel client, DescribeVisitor visitor, uint8_t first_id = 0) noexcept;

	static std::size_t list_groups(AccessLevel client, uint8_t* groups, std::size_t capacity) noexcept;
	static std::size_t list_ids(Group group, AccessLevel client, uint8_t* ids, std::size_t capacity) noexcept;

	template<typename T, typename = std::enable_if_t<std::is_same_v<T, Group>>>
	static std::size_t list_groups(AccessLevel client, T* groups, std::size_t capacity) noexcept;
};
```

## Формы команд

| Request | Response | Сигнатура функции владельца | Пример |
| --- | --- | --- | --- |
| — | — | `bool() noexcept` | Wi-Fi `disconnect` |
| ✓ | — | `bool(const Request&) noexcept` | Форма поддерживается библиотекой |
| — | ✓ | `bool(Response&) noexcept` | Wi-Fi `status` |
| ✓ | ✓ | `bool(const Request&, Response&) noexcept` | Wi-Fi `connect` |

При наличии аргумента `invoke` требует указатель на корректный объект нативного типа и размер ровно `sizeof` этого типа. У отсутствующего аргумента размер 0, указатель игнорируется. Сравнение размеров является проверкой формы вызова. Два разных типа одинакового размера по этому признаку не различаются. Вызывающему нужны правильные типы заранее. `Info` при `describe` содержит только `request_size` и `response_size` с нулём для отсутствующего объекта. Метаданные не вызывают функцию. При отказе `Info` остаётся прежним. Внешний клиент получает вместо размеров один байт с двумя признаками: есть ли Request и есть ли Response ([формат](Application_Protocol.md#метаданные)).

## Сериализованный вызов

`invoke_serialized` принимает те же Request и Response в виде байтов. Request должен занимать весь вход, без Request вход пуст. Response записывается и при `ok`, и при `failed`. Его использует библиотека прикладного протокола внутри прошивки. К GATT она ещё не подключена, поэтому передать команду с телефона пока нельзя.

Поля передаются подряд без выравнивания, многобайтовые числа — little-endian, строка — байты с завершающим `\0`, перечисление — один байт. У ответа `scan` после `count` и `total` идут только `count` записей. Порядок полей совпадает с порядком в таблицах [WifiManager API](WifiManager_API.md).

## Результаты и перечисление

| `AccessResult` | Вызвана функция | Существенные данные |
| --- | --- | --- |
| `not_found` | Нет | Адрес отсутствует. Response остаётся прежним. |
| `denied` | Нет | Уровень клиента ниже требуемого. Response остаётся прежним. |
| `rejected` | Нет | `invoke`: размер не совпал или нет обязательного объекта. `invoke_serialized`: байты запроса не разобраны или после запроса остались лишние. Response остаётся прежним. |
| `buffer_too_small` | Нет | Только `invoke_serialized`: нет места под наибольший возможный Response команды. |
| `ok` | Да, вернула `true` | Response, если предусмотрен, содержит данные владельца. |
| `failed` | Да, вернула `false` | Response может содержать прикладной код и другие информативные поля. Их трактует контракт команды. |

`unsupported` не используется. `describe_group` перечисляет метаданные доступных для вызова команд и поддерживает продолжение с `first_id`. `list_groups` и `list_ids` используют то же право вызова. Вызов группы или нескольких команд одной Access-операцией отсутствует.

Различайте `AccessResult::rejected` и прикладной отказ. Например, `set_ip_config` с типизированным, но недопустимым IPv4 получает `AccessResult::failed` с `Ip_update::rejected` в Response. У `disconnect` при `failed` Response отсутствует, состояние проверяется отдельной командой. [Контракты команд WifiManager](WifiManager_API.md) описывают, какие поля доступны.

Источники реализации — `Golosock_lib/common/commands/{command.h,command.cpp,command_access.cpp}`.
