# Settings — конфигурация устройства

`sat::SettingsAccess` предоставляет синхронный доступ с этапа `SERVICE`. Владелец определяет тип, исходное значение, правила валидации, доступ и реакцию на изменение. Алгоритмы записи и сохранения находятся в Settings и вызываются через интерфейс `SettingBase`.

## Публичные сигнатуры

Из `Golosock_lib/common/settings/settings_access.h`, пространство имён `sat`. Перегрузки с `Id` принимают enum с базовым типом `uint8_t`.

```cpp
class SettingsAccess
{
public:

	using Result = AccessResult;

	struct Info
	{
		DataType	type;
		SettingKind	kind;
		std::size_t	value_size;
		bool readable;
		bool writable;
		bool has_description;

		bool persistent;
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

	struct WriteItem
	{
		Group		group;
		uint8_t		id;
		const void*	value;
		std::size_t	size;

		Result		result;
	};

	struct DescribeItem
	{
		Group	group;
		uint8_t	id;
		Info	info;

		const void* description;
	};

	using ReadVisitor		= etl::delegate<bool(const ReadItem&)>;
	using DescribeVisitor	= etl::delegate<bool(const DescribeItem&)>;

	SettingsAccess() = delete;

	static Result read(Group group, uint8_t id, AccessLevel client, void* value, std::size_t capacity, std::size_t& size) noexcept;

	static Result write(Group group, uint8_t id, AccessLevel client, const void* value, std::size_t size) noexcept;

	static Result describe(Group group, uint8_t id, AccessLevel client, Info& info, void* description = nullptr, std::size_t capacity = 0) noexcept;

	template<typename Id, typename = detail::EnableSettingEnumId<Id>>
	static Result read(Group group, Id id, AccessLevel client, void* value, std::size_t capacity, std::size_t& size) noexcept;

	template<typename Id, typename = detail::EnableSettingEnumId<Id>>
	static Result write(Group group, Id id, AccessLevel client, const void* value, std::size_t size) noexcept;

	template<typename Id, typename = detail::EnableSettingEnumId<Id>>
	static Result describe(Group group, Id id, AccessLevel client, Info& info, void* description = nullptr, std::size_t capacity = 0) noexcept;

	static std::size_t read_many(AccessLevel client, ReadItem* items, std::size_t count) noexcept;
	static std::size_t write_many(AccessLevel client, WriteItem* items, std::size_t count) noexcept;

	static bool read_group(Group group, AccessLevel client, void* buffer, std::size_t capacity, ReadVisitor visitor, uint8_t first_id = 0) noexcept;
	static bool describe_group(Group group, AccessLevel client, void* buffer, std::size_t capacity, DescribeVisitor visitor, uint8_t first_id = 0) noexcept;

	static std::size_t list_groups(AccessLevel client, uint8_t* groups, std::size_t capacity) noexcept;
	static std::size_t list_ids(Group group, AccessLevel client, uint8_t* ids, std::size_t capacity) noexcept;

	template<typename T, typename = std::enable_if_t<std::is_same_v<T, Group>>>
	static std::size_t list_groups(AccessLevel client, T* groups, std::size_t capacity) noexcept;
};
```

## Чтение, запись и перебор

| Операция | Поведение |
| --- | --- |
| `read` | Копирует целое нативное значение. `describe` перед чтением необязателен. `size` возвращает фактический размер, необходимую ёмкость при `buffer_too_small` или 0 при остальных отказах. |
| `write` | Передаёт нативное значение в типизированный setter. `ok` означает принятие, в том числе запись того же значения. |
| `describe` | На `ok` заполняет `Info` и при наличии места копирует специализированное описание. При отказе `Info` остаётся прежним. |
| `read_many`, `write_many` | Адресные операции в порядке входа с отдельным `result` и счётчиком успешных. |
| `read_group` | Обходит доступные для чтения настройки, включая результаты неудачных чтений. `ReadItem::value` ссылается на общий буфер, содержимое которого можно использовать при `ok`. |
| `describe_group` | Обходит доступные для описания настройки. Буфер описания необязателен, `DescribeItem::description` равен `nullptr` при `has_description == false`. |
| `list_groups`, `list_ids` | Дают группы и ID с доступом к описанию. |

Пороги чтения и записи независимы. Описание доступно при наличии хотя бы одного из двух прав. `readable` и `writable` в `Info` вычисляются для данного клиента. Известный запрещённый адрес даёт `denied`, отсутствующий — `not_found`. `unsupported` применяется к чтению и записи с `DataType::none`. `rejected` означает отказ низлежащего чтения или записи, включая некорректное представление, размер и валидацию. `failed` здесь не используется. Правила перечисления общие для [всех реестров](Architecture.md).

## Типы и метаданные

`Info.type` — [DataType](Common_Types.md), `kind` выбирает нативное специализированное описание, `value_size` — размер скаляра или ёмкость строки с NUL. `persistent` отражает политику сохранения (`false` для `ram_only`), поэтому не подтверждает фактическую запись во flash. `has_description` сообщает, скопировано ли описание. Оно может отсутствовать при `ok`, если вид не поддерживается, буфер отсутствует или мал. Для подбора ёмкости внутри прошивки используется `sat::description_size(type, kind)` из `setting.h`. Нужный размер описания `describe` отдельно не возвращает.

| `SettingKind` | Классы и содержимое специализированного описания | Проверка значения |
| --- | --- | --- |
| `plain = 0` | Скалярный `Setting<T>`: `ValueDescription<T>{default_value}`. `StringSetting<N>` — без специализированного описания. | Скаляр записывается точным `sizeof(T)`, bool проверяется на нативные `false` и `true`. Строка проверяется по ёмкости и терминатору. |
| `numeric = 1` | `NumericSetting<T>`: `NumericDescription<T>{default_value, min, max, step, unit}`. | `min <= value <= max`. `step` — подсказка интерфейса, кратность ему не проверяется. |
| `enumeration = 2` | `EnumSetting<E, N>`: `EnumDescription<Underlying>{default_value, values, count}`. `values` — `const void*` на неизменяемый массив владельца, `count` — число элементов. | Допустимы только объявленные варианты. В нативном коде брать элементы через копирование байтов в базовый целочисленный тип. |

`BlobSetting<N>` хранит внутренние данные прошивки. Он закрыт на любом уровне доступа, поэтому адрес такой настройки даёт `denied`, а в списках её нет.

Владелец может уточнять поведение типизированного setter. Например, настройки SNTP будят задачу синхронизации после принятой записи. Общие правила размера и NUL приведены в [словаре](Common_Types.md).

Внешний клиент получает метаданные отдельными полями: тип, флаги, ёмкость строки, значение по умолчанию, пределы, шаг, единицу и сами допустимые значения. Указателей и нативных размеров в сообщении нет. Формат описан в [прикладном протоколе](Application_Protocol.md#метаданные).

## Принятие, применение и сохранение

`write == ok` подтверждает принятие настройки владельцем. Повторное чтение показывает текущее RAM-значение. Для реального эффекта владелец может применить его позже или при следующей операции. Например, `TimeService` получает уведомление об изменении политики и пересматривает источник времени своей задачей.

Политики `SavePolicy`: `immediate = 0` ставит изменившуюся настройку в очередь асинхронной записи, `deferred = 1` оставляет её для периодического сохранения или явного `save()` владельца, `manual = 2` требует явного `save()`, `ram_only = 3` использует только RAM. Текущий период фонового прохода равен 60 с. Все [настройки времени](Object_Catalog.md) используют `immediate`. Публичных Access-операций для принудительного сохранения, сброса, проверки результата записи отдельной настройки и подписки нет.

Внутренние подписчики `SettingsService` получают `SettingChanged { group, id }` в задаче Settings. Изменения одной настройки могут объединяться, событие не содержит значения. Подписчик перечитывает текущее значение или метаданные. Стандартная повторная запись того же значения не создаёт события изменения. Событие не подтверждает запись во flash или прикладное применение.

При отказе записи RAM-значение сохраняется, настройка остаётся dirty, а Error `settings / 2` принимает `write_failed`. Применимые автоматические политики повторяют запись в фоновом проходе. `manual` требует явного повторного `save()`. Общая ошибка снимается, когда после успешной записи ни у одной настройки нет ошибки сохранения. При отказе инициализации NVS прошивка использует RAM, фоновые записи подавлены, диагностика — `settings / 3`. По `persistent` и `ok` нельзя выводить, что значение переживёт перезапуск. Отказ первичной загрузки при доступном хранилище отражается в `settings / 1`.

Источники реализации — `Golosock_lib/common/settings/{setting.h,setting.tpp,setting.cpp,settings_access.cpp,settings_service.h,settings_service.cpp}`.
