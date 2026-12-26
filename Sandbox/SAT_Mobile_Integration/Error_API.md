# Error — текущее состояние диагностических точек

`sat::ErrorAccess` читает точки по `Group + source`. `source` является ID внутри реестра Error. Точки с `state == 0` тоже читаются и перечисляются. Успешный доступ и активность точки — два отдельных результата. Например, `AccessResult::ok` и `ErrorState::timeout` означают успешное чтение активной диагностики.

## Публичные сигнатуры

Из `Golosock_lib/common/error/{error.h,error_access.h}`, пространство имён `sat`.

```cpp
struct ErrorInfo
{
	uint8_t group;
	uint8_t source;
	uint8_t type;
	uint8_t state;
};
```

```cpp
class ErrorAccess
{
public:

	using Result = AccessResult;

	struct ReadItem
	{
		ErrorInfo	info;
		Result		result;
	};

	using ReadVisitor = etl::delegate<bool(const ReadItem&)>;

	ErrorAccess() = delete;

	static Result read(Group group, uint8_t source, AccessLevel client, ErrorInfo& info) noexcept;

	template<typename Source, typename = std::enable_if_t<std::is_enum_v<Source> && std::is_same_v<std::underlying_type_t<Source>, uint8_t>>>
	static Result read(Group group, Source source, AccessLevel client, ErrorInfo& info) noexcept;

	static std::size_t read_many(AccessLevel client, ReadItem* items, std::size_t count) noexcept;

	static bool read_group(Group group, AccessLevel client, ReadVisitor visitor, uint8_t first_id = 0) noexcept;

	static std::size_t list_groups(AccessLevel client, uint8_t* groups, std::size_t capacity) noexcept;
	static std::size_t list_ids(Group group, AccessLevel client, uint8_t* ids, std::size_t capacity) noexcept;

	template<typename T, typename = std::enable_if_t<std::is_same_v<T, Group>>>
	static std::size_t list_groups(AccessLevel client, T* groups, std::size_t capacity) noexcept;
};
```

| Поле `ErrorInfo` | Смысл |
| --- | --- |
| `group` | Числовой код функциональной группы. |
| `source` | Идентификатор точки в группе, например Wi-Fi connection = 5. |
| `type` | Постоянная классификация области диагностики, `ErrorType`. |
| `state` | Текущее 8-битное состояние, обычно `ErrorState`. Ноль означает отсутствие активной ошибки. |

Нативный размер `ErrorInfo` — 4 байта. Имена точек задаёт [каталог](Object_Catalog.md). Код `state` не является `esp_err_t` или кодом отключения драйвера Wi-Fi.

## Словарь Error

| Код `ErrorType` | Имя | Смысл |
| ---: | --- | --- |
| 1 | `initialization` | Инициализация подсистемы |
| 2 | `storage` | Хранилище |
| 3 | `configuration` | Конфигурация |
| 4 | `connection` | Соединение |
| 5 | `operation` | Рабочая операция |

| Код `ErrorState` | Имя | Смысл |
| ---: | --- | --- |
| 0 | `ok` | Неактивна |
| 1 | `failed` | Общий отказ |
| 2 | `invalid_data` | Некорректные данные |
| 3 | `write_failed` | Ошибка записи |
| 4 | `timeout` | Истёк срок ожидания |
| 5 | `read_failed` | Ошибка чтения |
| 6 | `apply_failed` | Ошибка применения |
| 7 | `request_failed` | Ошибка выполнения или запуска запроса |
| 8 | `disconnected` | Соединение потеряно |
| 9 | `lost_ip` | IP-адрес потерян |
| 10 | `name_resolution_failed` | Ошибка разрешения имени |
| 11 | `socket_failed` | Ошибка сокета |
| 12 | `unsynchronized` | Синхронизация отсутствует |
| 13 | `rate_limited` | Ограничена частота запросов |
| 14 | `access_denied` | Доступ запрещён источником ошибки |
| 15 | `access_restricted` | Доступ ограничен источником ошибки |

Это общий словарь из `error_codes.h`. Какой код возможен на конкретной точке, определяет её владелец. Резервный DEV-тест использует в том числе значения `type` 0 и 7 вне рабочего словаря.

## Чтение и доступ

`read` заполняет `ErrorInfo` при `ok`. При отказе ранее переданное значение остаётся прежним. Для `read_many` входом служат `info.group` и `info.source` каждого элемента, при успехе заполняется весь `info`. `read_group` возвращает каждую видимую точку с `result == ok` по возрастанию `source`, включая неактивные. `list_groups` и `list_ids` перечисляют доступные группы и источники. Чтение каждого состояния независимо, поэтому обход не формирует согласованный снимок всех ошибок.

Сейчас `Error::has_read_access` всегда возвращает `true`; доступ есть у любого действительного уровня, включая `open`. `denied` предусмотрен в коде Access, но текущая политика эту ветку не активирует. Для неизвестного адреса возвращается `not_found`.

Access выдаёт текущую величину без времени события, истории переходов и уведомлений. Журнал и подписки существуют во внутреннем `ErrorBackend` и через ErrorAccess недоступны. Состояние может измениться между чтениями и пропустить кратковременную ошибку. Сброс ошибки принадлежит владельцу точки.

Источники реализации — `Golosock_lib/common/error/{error.h,error_codes.h,error_access.cpp,error_backend.h}`.
