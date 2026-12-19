# Color Book · iOS · ітерація 16

Звіт про застосування палітри до наявного UI, 19.12.2026. Нових продуктових екранів чи сценаріїв не створено.

## Джерела та межі

- Наданий `SAT_Home_I16_Color_Book_iOS.md`.
- [Figma Color Book](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=389-6988) — отримані design context та screenshot; усі сім HEX збігаються з документом.
- [Confluence Color Book](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/17235971/Color+Book), версія 1, та [Design System](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/196837/Design+System) — прочитані без змін.
- Звірені кольорові ролі Figma HOME `17:14`, DDET Connected `17:35`, DDET Failed `17:41`, DATA `370:3012`. У DDET/DATA статусні поверхні використовують 8% SATTeal / SATRed.

Працювали в поточному SATHomeiOS. Згадки SATConnect у вхідному документі не є командою перейменування. Remote, Figma та Confluence не змінювалися. BLE, моделі, сховище, тексти, шрифти, геометрія й сценарії навігації в межах Color Book не змінювалися. Окремо на прохання користувачки відображення журналу Dev console змінено на newest-first; це належить до коміту консолі.

## Централізовані кольори

Точні значення зберігаються тільки у семи sRGB Color Sets в `Assets.xcassets`:

| Color Set | HEX | Семантичний доступ SwiftUI |
| --- | --- | --- |
| SATRed | #E3000F | `SATStyle.accent` |
| SATBlack | #000000 | `SATStyle.ink` |
| SATWhite | #FFFFFF | `SATStyle.surface` |
| SATGraphite | #454E52 | `SATStyle.secondary` |
| SATTeal | #12879F | `SATStyle.information`, `connectedText` |
| SATGray | #C7CBCD | `SATStyle.border`, недоступні кнопки |
| SATLightGray | #F0F2F3 | `SATStyle.card`, `control` |

Для UIKit ті самі ресурси доступні за канонічним ім’ям через `UIColor(named:)`; другого набору RGB у коді немає. `connected` — SATTeal з opacity 0.08, тло помилки — SATRed з opacity 0.08. Інформаційні межі в технічному екрані — SATTeal 0.15. Прозорість pressed-стану 0.8 збережена.

Існуючий `AccentColor` використовується налаштуванням Global Accent Color Name, тому не видалений. Його `Contents.json` є символічним посиланням на `../SATRed.colorset/Contents.json`: це сумісне ім’я того самого SATRed, без незалежної копії RGB або восьмого базового кольору. `actool` успішно компілює обидва імені, перевірено також через UIColor у запущеному unit-тесті. Під час перенесення репозиторію потрібно зберігати symlink, а не редагувати його як окрему палітру.

## Змінені ресурси й файли

| Файл / ресурс | Зміна |
| --- | --- |
| `Assets.xcassets/{SATRed,SATBlack,SATWhite,SATGraphite,SATTeal,SATGray,SATLightGray}.colorset/Contents.json` | Сім канонічних кольорів, universal sRGB, без альтернативної Dark Mode палітри |
| `Assets.xcassets/AccentColor.colorset/Contents.json` | Alias на SATRed, попередній червоний прибрано |
| `Views/SATComponents.swift` | Семантичні ролі, основні/недоступні кнопки, картки, placeholder, статуси, навігаційні поверхні, забарвлення піктограм |
| `Views/HomeView.swift` | Brand accent, помилки, фон, кнопка Dev console, піктограми, tint picker |
| `Views/AddDeviceScreen.swift` | Фон нижньої панелі; збережені спільні компоненти |
| `Views/DeviceDetailsScreen.swift` | Текст, поверхні форми й нижньої панелі, destructive-дія, placeholder |
| `Views/DataExchangeScreen.swift` | Лічильник помилки, фон, tint picker |
| `Views/DevConsoleScreen.swift` | Фони, neutral/error/positive-ролі, switch, divider, placeholder |
| `Views/RootView.swift` | Базовий білий фон; початкові ink/tint лишаються SATBlack |
| `Views/Services.swift` | Старі сині/зелені/червоні й системні secondary-кольори замінено токенами, material-поверхні — нейтральними поверхнями |
| `SATHomeiOSTests/ColorBookTests.swift` | Перевірка скомпільованої палітри/alias та геометрії/alpha піктограм |
| `SATHomeiOSUITests/SATHomeiOSUITests.swift` | Додаткове screenshot-вкладення на наявному кроці валідації токена, без зміни перевірюваного сценарію |

Реалізованих HMAN/Checkbox-екранів у цьому репозиторії немає; їх не додавали.

## Піктограми й винятки аудиту

`SATSettings.png`, `SATBluetooth.png`, `SATEmptyHome.png` містили запечені старі кольори та непрозоре біле тло. Звичайний template-rendering перетворював би це на прямокутник. `SATStyle.icon` використовує кешовану нормалізовану alpha-маску наявного зображення й стандартний template tint: колір визначає SATStyle, контур і розмір беруться з початкового PNG. Нових зображень, шрифтів чи іконок не додано. Зміна застосовується лише до цих трьох монохромних UI-піктограм; зображення виробів і AppIcon не обробляються.

Початкові PNG побайтно збігаються з HEAD. Старі RGB у самих вихідних PNG залишилися як дані джерела маски, не як кольори відображення. М’якість низькороздільних растрових контурів збережена; заміна/перемальовування графіки не входить до цього завдання.

Аудит Swift-коду не знайшов власних UI-визначень старої палітри, прямих `Color(red:...)` / `Color(white:...)` чи `.red/.green/.blue/.orange/.gray/.secondary` у модифікаторах кольору. У Views залишено тільки сім `Color("SAT…")` в SATStyle. Числа у коді обробки mask — байти зображення й alpha, а не додаткові RGB-токени.

Системні діалоги, клавіатура, індикатори, нативна glass-навігація та внутрішнє відображення стандартних iOS-контролів залишаються під керуванням ОС. Для власних полів встановлено SATGraphite prompt, для активних picker/switch — SATRed tint. Усі SwiftUI Divider мають SATGray overlay. Історичний `work/dev-console-preview.html` не входить у застосунок і не є актуальним runtime UI.

## Контраст

**Verdict: FAIL** для частини затверджених статусних поєднань із дрібним текстом. Базові HEX та шрифти самовільно не змінювалися.

Розрахунок WCAG 2.1, sRGB; прозорі статусні фони скомпоновано над SATWhite.

| Foreground / background | Контраст | Оцінка |
| --- | --- | --- |
| SATBlack / SATWhite | 21.00:1 | PASS, звичайний текст |
| SATGraphite / SATWhite | 8.52:1 | PASS, звичайний текст |
| SATGraphite / SATLightGray | 7.59:1 | PASS, звичайний текст |
| SATWhite / SATRed | 4.91:1 | PASS, текст основної кнопки |
| SATTeal / SATWhite | 4.21:1 | FAIL для звичайного дрібного тексту; не досягає 4.5:1 |
| SATTeal / SATTeal 8% над білим | 3.81:1 | FAIL для звичайного дрібного тексту; PASS для великого тексту/значущих іконок за порогом 3:1 |
| SATRed / SATRed 8% над білим | 4.26:1 | FAIL для звичайного дрібного тексту |
| SATGray / SATWhite | 1.63:1 | Не використовувати для основного тексту або як єдину значущу межу; недоступні елементи мають виняток WCAG |

Конкретні місця: позитивний текст `Message received after send` у `Views/Services.swift` на світлому teal-тлі; footnote текст мережевої помилки у status-картці `Views/DevConsoleScreen.swift` на світлому red-тлі. Connected/failed заголовки у SATConnectionCard також потребують оцінки як звичайний 16-pt semibold текст, без автоматичного зарахування до large/bold.

Пропозиція для погодження дизайну: для дрібного тексту таких карток використовувати SATGraphite, залишаючи SATTeal/SATRed для значка, акценту та тла. Це підвищує контраст без зміни базових HEX, але змінює затверджену роль тексту; у цій роботі таку зміну не робили.

## Перевірки та обмеження

- Debug для iPhone та симулятора збирається; Release для симулятора збирається. До явного дозволу користувачки iPhone не перезапускали. Після прохання «як домалюєш з новими кольорами — запускай» оновлену Debug-збірку успішно запущено на Olena’s iPhone через RunProject без дебагера.
- RunSomeTests: 24 наявні перевірки пройдено; після додавання перевірок ресурсів окремо 2/2 ColorBookTests пройдено. Перевірено точне native UIColor-resolve усіх семи sRGB кольорів і AccentColor alias, розміри 24×24 / 14×22 / 48×48, наявність прозорого тла й непрозорого контуру масок.
- Візуально оглянуті XCTest screenshots iPhone 16 Simulator: HOME normal/disabled, ADD із недоступним Bluetooth, DEV із помилкою валідації токена та enabled/disabled-input станами. Немає нових накладень чи обрізання; settings має форму шестерні, без чорного прямокутника.
- Connected/failed BLE-картки та DATA звірено за кольоровими ролями design context і кодом; повний візуальний прогін цих станів на фізичному пристрої не виконувався.
- Наявний англійський рядок стану Bluetooth на ADD не змінювали: локалізація поза межами завдання.
- Порівняння з передпалітровим знімком підтверджує: усі `Classes/*.swift` залишилися незмінними під час Color Book. Попередні незакомічені DEV/BLE-зміни збережені.
- Групування комітів: DEV Console (включно з newest-first), BLE fragment sizing, Color Book. Конкретні ревізії доступні в `git log`. Для розділення використано передпалітровий знімок `/tmp/sat-before-colorbook-20261219-213945`; файл snapshot DevConsoleScreen містить окремо погоджений newest-first follow-up, початкові head.patch/index.patch не переписувалися. Публікація виконується лише за окремим дозволом користувачки.
