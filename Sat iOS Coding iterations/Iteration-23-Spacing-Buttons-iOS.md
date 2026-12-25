# Ітерація 23 — відступи й кнопки iOS

Дата: 2026-12-25. Базовий HEAD `78d7b70` (кінець I22). Коміт локальний, push — за вказівкою користувачки.

## Завдання

Привести відступи й кнопки до дизайну. Змінити лише перелічене: стилі `SATPrimaryButtonStyle` / `SATSecondaryButtonStyle`, відступи екранів «Інформація про пристрій» і «Обмін даними». Не змінювати тексти, локалізацію, кольори в Assets, тіні й радіуси карток, `SATConnectionCard`, екрани налаштувань, консоль розробника, логіку Bluetooth; не додавати зображень. `CreateHomeSheet` — окреме завдання. Автоматичні тести без підтвердження не запускати.

## Підсумковий стан

Усі перелічені значення змінено точно за завданням, Debug-збірка схеми `SATHomeiOS-Debug` успішна. Перша перевірка знайшла дві проблеми: верхня тінь першої картки на «Інформації про пристрій» обрізалася шапкою, а на «Обміні даними» сіра панель контрастувала з білим (у темній — чорним) системним тлом вмісту. Обидві виправлено в доповненні I23-005…006 (відступ згори 4 залишено — він відповідає дизайну). UI-тести: 12 пройдено, 1 пропущено; unit-тести не запускалися.

## Зміни

| ID | Що зроблено | Файли |
| --- | --- | --- |
| I23-001 | **Висота кнопок.** `SATPrimaryButtonStyle` і `SATSecondaryButtonStyle`: `.frame(maxWidth: .infinity, minHeight: 22)` + `.padding(.vertical, 12)` → `minHeight: 38` + `.padding(.vertical, 8)`. Мінімальна висота 54 (була 46), з великим текстом кнопка росте. Радіус 12, шрифт, горизонтальний відступ 16 не змінено. Стиль спільний: зміна діє й на кнопки в `HomeView`, `AddDeviceScreen`, `Services.swift` | `Views/SATComponents.swift` |
| I23-002 | **Тло вторинної кнопки.** Активна — `SATStyle.surface` замість `SATStyle.control`; вимкнена — `SATStyle.disabled`, як була. Зараз у застосунку вторинна кнопка є лише вимкненою («Відновити доступ» на головному), тож активний варіант видно тільки в Preview | `Views/SATComponents.swift` |
| I23-003 | **«Інформація про пристрій».** Вміст: горизонтальний відступ 24 → 12, spacing карток 12 → 14, відступ згори 12 → 4. Нижня панель: горизонтальний відступ 24 → 12; spacing 12 і вертикальний відступ 12 не змінено. `CreateHomeSheet` не змінено | `Views/DeviceDetailsScreen.swift` |
| I23-004 | **«Обмін даними».** Вміст: горизонтальний відступ 24 → 12, згори 24 → 16, spacing 16 без змін. Нижня панель: горизонтальний відступ 24 → 12, spacing 12 → 10, тло `SATStyle.surface` → `SATStyle.background`. Поле вводу не змінено (тло `SATStyle.card`, радіус 12, відступ 14) | `Views/DataExchangeScreen.swift` |

### Доповнення

| ID | Що зроблено | Файли |
| --- | --- | --- |
| I23-005 | **Тло «Обміну даними».** На `ScrollView` додано `.background(SATStyle.background.ignoresSafeArea())`, як у `DeviceDetailsScreen`: вміст, шапка й нижня панель одного тону в обох темах | `Views/DataExchangeScreen.swift` |
| I23-006 | **Шапка, прозора до прокручування.** `SATNavigationTitle` отримав необов’язковий параметр `transparentUntilScrolled` (за замовчуванням `false`). Коли він увімкнений, тло `SATNavigationHeader` прозоре, поки вміст не прокручено, і стає `SATStyle.background`, щойно вміст заходить під шапку. Положення береться через `onScrollGeometryChange` (`contentOffset.y + contentInsets.top > 0`). Параметр увімкнено лише в `DeviceDetailsScreen`; решта екранів передають `false` і мають непрозору шапку, як раніше. Відступ згори 4, тінь і радіус картки не змінено | `Views/SATComponents.swift`, `Views/DeviceDetailsScreen.swift` |
| I23-007 | **Тест `ColorBookTests`.** Зі списку `legacyIconMasksKeepDimensionsAndTransparentBackground()` прибрано `SATSettings`: такого ассета немає з I21, а нова іконка `SATSettingsVector` (SVG) малюється напряму через `Image`, не через `SATStyle.icon` / `SATIconMask`, тож цей тест її не стосується. Перевіряються `SATBluetooth` і `SATEmptyHome` (рішення користувачки, варіант 2) | `SATHomeiOSTests/ColorBookTests.swift` |

## Перевірки

| Перевірка | Результат |
| --- | --- |
| Debug-збірка, схема `SATHomeiOS-Debug` | Успішно, нових попереджень немає (лише стандартна примітка AppIntents metadata) |
| Кнопки (тимчасовий Preview; iPhone 17 Pro і SE) | [Світла](Artifacts/Iteration-23/buttons-light.png), [темна](Artifacts/Iteration-23/buttons-dark.png), [SE, AX 5](Artifacts/Iteration-23/buttons-SE-AX5.png). Стандартна висота ≈ 54 pt (91 px на знімку при 1,714 px/pt). На AX 5 кнопки ростуть, текст не обрізається; «Підключитис / я» розривається посередині слова (ширина кнопок не змінювалась) |
| Головний екран (тимчасовий Preview з `Coordinator()`, порожній дім) | [Світла](Artifacts/Iteration-23/home-light.png), [темна](Artifacts/Iteration-23/home-dark.png): кнопки 54, нічого не перекривають. [SE, AX 5](Artifacts/Iteration-23/home-SE-AX5.png): кнопки лежать поверх тексту порожнього стану. Причина — панель кнопок у `safeAreaInset` без тла над `ScrollView`; так було й до I23, кнопки лише стали вищими. Текст можна прокрутити над кнопки. `HomeView` не входить у завдання, не змінено |
| «Додати пристрій» (Preview, Bluetooth недоступний) | [Світла](Artifacts/Iteration-23/add-device-light.png), [темна](Artifacts/Iteration-23/add-device-dark.png): добре. [SE, AX 5](Artifacts/Iteration-23/add-device-SE-AX5.png): та сама прозора панель поверх вмісту, що й на головному; не змінено |
| «Інформація про пристрій» | Справжній екран у Preview і на симуляторі не відкрити: потрібен `CBPeripheral`. Перевірено **копію верстки** (тимчасовий Preview з тими самими компонентами й новими значеннями): [світла](Artifacts/Iteration-23/device-details-mirror-light.png), [темна](Artifacts/Iteration-23/device-details-mirror-dark.png), [SE, AX 5](Artifacts/Iteration-23/device-details-mirror-SE-AX5.png). Бічні тіні не обрізаються, кнопка не перекриває вміст. **Верхня тінь першої картки обрізається** непрозорою шапкою рівною лінією: [збільшено](Artifacts/Iteration-23/device-details-top-shadow-zoom.png) |
| «Обмін даними» | Так само копія верстки: [світла](Artifacts/Iteration-23/data-exchange-mirror-light.png), [темна](Artifacts/Iteration-23/data-exchange-mirror-dark.png), [SE, AX 5](Artifacts/Iteration-23/data-exchange-mirror-SE-AX5.png). Поле вводу тепер відрізняється від панелі. Панель не перекриває вміст (непрозора; на AX 5 займає більшу частину екрана, вміст прокручується). Екран не має власного тла, тож вміст лежить на системному білому / чорному, а панель — сіра `SATStyle.background`: видно межу двох тонів |
| Доповнення: Debug-збірка | Успішно, до й після видалення тимчасових Preview; нових попереджень немає |
| Доповнення: «Інформація про пристрій» (копія верстки зі справжнім `SATNavigationTitle`, iPhone 17 Pro) | Не прокручено: [світла](Artifacts/Iteration-23/addendum-device-details-top-light.png), [темна](Artifacts/Iteration-23/addendum-device-details-top-dark.png), [збільшено](Artifacts/Iteration-23/addendum-device-details-top-shadow-zoom.png) — тінь першої картки видно повністю, без різкого краю. Прокручено: [світла](Artifacts/Iteration-23/addendum-device-details-scrolled-light.png), [темна](Artifacts/Iteration-23/addendum-device-details-scrolled-dark.png) — шапка непрозора, текст крізь неї не просвічує. Перехід між станами під час прокручування пальцем не перевірявся |
| Доповнення: «Обмін даними» (копія верстки) | [Світла](Artifacts/Iteration-23/addendum-data-exchange-light.png), [темна](Artifacts/Iteration-23/addendum-data-exchange-dark.png): шапка, вміст і панель одного тону, межі немає |
| UI-тести (2026-12-25, за згодою користувачки; набір `SATHomeiOSUITests`, симулятор iPhone 17 Pro, iOS 26.3.1; після доповнення, HEAD `f0a6a0d`) | **13 тестів: 12 пройдено, 0 впало, 1 пропущено.** Пропущено `LogoUITests/testAppIconOnHomeScreenAndSearch` власною умовою тесту (пошук SpringBoard недоступний), як і раніше. Після тестів активний пункт запуску повернуто на iPhone користувачки |
| Unit-тести (`SATHomeiOSTests`) | Повний набір не запускався. Користувачка запустила його сама й показала знайомий збій `ColorBookTests` (`SATSettings`). Після I23-007 за згодою запущено лише цей тест (симулятор iPhone 17 Pro): **1 пройдено**. Після тесту пункт запуску повернуто на iPhone користувачки |
| Фізичний iPhone, справжні екрани пристрою | **Не перевірялося**; пристрій SAT зараз не працює (I22) |

Усі тимчасові Preview після перевірки видалено; `Views/SATComponents.swift` збігається з версією до них, крім змін I23-001, I23-002 і I23-006.

## Відкриті питання

1. ~~**Тінь першої картки на «Інформації про пристрій».**~~ **Закрито** (I23-006): відступ 4 залишено за дизайном, шапка прозора до прокручування.
2. ~~**Тло «Обміну даними».**~~ **Закрито** (I23-005).
3. **Прозора панель кнопок на головному й «Додати пристрій»** на AX-розмірах лежить поверх вмісту (було й до I23).
4. **Розрив слова в кнопках** на AX 5 («Підключитис / я»).

## Частини ітерації 23

2026-12-25 за рішенням користувачки роботи, оформлені як ітерації 24 і 25, об’єднано з ітерацією 23. Наступна нова ітерація матиме номер 24. Старі повідомлення комітів не змінювались (історію Git не переписано).

| Частина | Тема | Коміти | Звіт |
| --- | --- | --- | --- |
| 1 | Відступи й кнопки, доповнення (тло «Обміну даними», прозора шапка), виправлення `ColorBookTests` | `77efbcf`, `67f371e`, `f0a6a0d`, `6b24d1d`, `f070516` | цей звіт |
| 2 (раніше 24) | Layout Book `SATLayout` | `8e1937a`, `145aac8` | [I23.2](Iteration-23-Part-2-Layout-Book-iOS.md) |
| 3 (раніше 25) | Молекула й бордова текстура на всіх екранах | `3271066` (правила для рішень із запізненням в `AGENTS.md` — окремо, `a034b11`) | [I23.3](Iteration-23-Part-3-Screen-Background-iOS.md) |
| 4 | Молекула як у Figma, відступи «Додати пристрій» | див. нижче | [I23.4](Iteration-23-Part-4-Molecule-Add-Device-iOS.md) |

## Наступний крок

Рішення щодо відкритих питань 3 і 4; за потреби — unit-тести; перевірити справжні екрани пристрою на iPhone, коли пристрій SAT запрацює.

Сценарій: [SC-001](../Sandbox/SC-001-first-device-ble.md). Знімок контексту: [Sandbox](../Sandbox/Snapshots/Розробка-ітерація-23.md). Попередня ітерація: [I22](Iteration-22-Connection-Card-iOS.md).
