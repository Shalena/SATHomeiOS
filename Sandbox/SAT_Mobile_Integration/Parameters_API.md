# Parameters — текущие значения

`sat::ParameterAccess` читает значения из источников, которые публикует владелец. Параметр предназначен для наблюдения. Настройка представляет конфигурацию с отдельной семантикой изменения и сохранения. Рабочая прошивка ESP32 на указанном коммите не регистрирует Parameter-объекты. [Примеры параметров](examples/parameters.synthetic.json) предназначены для разработки имитатора.

## Публичные сигнатуры

Из `Golosock_lib/common/parameters/parameter_access.h`, пространство имён `sat`. Enum-перегрузки принимают ID с базовым типом `uint8_t`.

```cpp
class ParameterAccess
{
public:

	using Result = AccessResult;

	struct Info
	{
		DataType	type;
		Unit		unit;
		std::size_t	value_size;
	};

	struct ReadItem
	{
		Group		group;
		uint8_t		id;
		void*		value;
		std::size_t	capacity;
		std::size_t	size;

		Result		result;
	};

	struct DescribeItem
	{
		Group	group;
		uint8_t	id;
		Info	info;
	};

	using ReadVisitor		= etl::delegate<bool(const ReadItem&)>;
	using DescribeVisitor	= etl::delegate<bool(const DescribeItem&)>;

	ParameterAccess() = delete;

	static Result read(Group group, uint8_t id, AccessLevel client, void* value, std::size_t capacity, std::size_t& size) noexcept;

	static Result describe(Group group, uint8_t id, AccessLevel client, Info& info) noexcept;

	template<typename Id, typename = detail::EnableParameterEnumId<Id>>
	static Result read(Group group, Id id, AccessLevel client, void* value, std::size_t capacity, std::size_t& size) noexcept;

	template<typename Id, typename = detail::EnableParameterEnumId<Id>>
	static Result describe(Group group, Id id, AccessLevel client, Info& info) noexcept;

	static std::size_t read_many(AccessLevel client, ReadItem* items, std::size_t count) noexcept;

	static bool read_group(Group group, AccessLevel client, void* buffer, std::size_t capacity, ReadVisitor visitor, uint8_t first_id = 0) noexcept;
	static bool describe_group(Group group, AccessLevel client, DescribeVisitor visitor, uint8_t first_id = 0) noexcept;

	static std::size_t list_groups(AccessLevel client, uint8_t* groups, std::size_t capacity) noexcept;
	static std::size_t list_ids(Group group, AccessLevel client, uint8_t* ids, std::size_t capacity) noexcept;

	template<typename T, typename = std::enable_if_t<std::is_same_v<T, Group>>>
	static std::size_t list_groups(AccessLevel client, T* groups, std::size_t capacity) noexcept;
};
```

## Операции

- `read` копирует полное текущее значение. При `ok` возвращает фактический `size`, при недостаточной ёмкости — `buffer_too_small` и требуемый размер. При `not_found`, `denied` или `rejected` размер равен 0. При отказе буфер остаётся прежним. `rejected` возможен, например, при отсутствующем буфере достаточной ёмкости.
- `describe` возвращает `Info {type, unit, value_size}`. После отказа `Info` остаётся прежним. Для скаляра `value_size` — точный нативный размер, для строки — текущая длина в байтах с NUL. Для получения длины строковый getter может вызываться уже при описании. Внешнему клиенту передаются тип, единица и длина строки ([формат](Application_Protocol.md#метаданные)), размер скаляра задаёт его тип.
- `read_many` читает указанные параметром `items` адреса и возвращает число успешных чтений. `read_group` посещает все доступные для чтения параметры начиная с `first_id`, передаёт общий буфер и индивидуальный результат, включая отказ.
- `describe_group` перебирает доступные описания. `list_groups` и `list_ids` перечисляют адреса с правом чтения. Для метаданных действует то же правило доступа, что и для значения. `unsupported` и `failed` не используются.

У владельца есть скалярные `VariableParameter<T>`, `AtomicParameter<T>`, `GetterParameter<T>` и строковые `StringParameter`, `GetterStringParameter`. Скаляры имеют тип из [DataType](Common_Types.md), строки — `string` и `Unit::none`. Адрес сохраняется, но значение и размер переменной строки могут измениться между `describe` и `read`, между двумя чтениями и даже между элементами группового обхода. `buffer_too_small` позволяет повторить чтение с возвращённой ёмкостью. Повтор тоже получает новое наблюдение. Подписок и записи в этом API нет.

Источники реализации — `Golosock_lib/common/parameters/{parameter.h,parameter.cpp,parameter_access.cpp}`.
