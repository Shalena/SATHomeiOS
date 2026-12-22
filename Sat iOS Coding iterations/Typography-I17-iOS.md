# Typography Book · iOS · ітерація 17

Дата: 2026-12-21. Реалізація в наявних екранах, без окремого екрана довідника.
Базовий коміт: `296fb15`. Зміни цієї ітерації не комітимо й не пушимо в межах цього завдання.

## Джерела

- Переданий документ `SAT_Home_I17_Typography_iOS.md`.
- [Typography Book, Confluence](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/17694728/Typography+Book), опублікована версія 2.
- [Typography Book, Figma](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=395-3053), перевірені десять локальних стилів і зображення фрейма через get_design_context. Сам фрейм довідника й його декоративні SVG не є новим екраном застосунку.
- [Color Book, попередній звіт](../Sandbox/Color-Book-I16-iOS.md). Палітра й відомі зауваження до її контрасту залишені без змін.

## Реалізація

`SATTypography` і `.satFont(...)` у `Views/SATComponents.swift` централізують гарнітуру, вагу, базовий розмір і категорію масштабування.

| Стиль Figma | Токен | Гарнітура / вага | pt | Dynamic Type |
| --- | --- | --- | --- | --- |
| SAT/HomeTitle | homeTitle | Nunito Sans 700 | 28 | title |
| SAT/ScreenTitle | screenTitle | Nunito Sans 700 | 24 | title2 |
| SAT/Navigation | navigation | Nunito Sans 700 | 20 | headline |
| SAT/Section | section | Nunito Sans 700 | 18 | title3 |
| SAT/Device | device | Nunito Sans 700 | 16 | headline |
| SAT/Body | body | Montserrat 400 | 16 | body |
| SAT/Secondary | secondary | Montserrat 400 | 14 | subheadline |
| SAT/Caption | caption | Montserrat 400 | 12 | caption |
| SAT/Metric | metric | Montserrat 400 | 32 | largeTitle |
| SAT/Button | button | Montserrat 600 | 16 | body |

`@ScaledMetric(relativeTo:)` отримує відповідну категорію, оновлює розмір зі SwiftUI environment і передає його в UIFont із явними осями variable font. Немає обмеження максимального Dynamic Type або зменшення абзаців, щоб умістити їх у фіксовану висоту. Системна підміна шрифту не використовується як штатне рішення.

Шрифти — оригінальні Nunito Sans і Montserrat із кирилицею з Google Fonts. TTF, OFL і точні джерела/контрольні суми містяться в `Resources/Typography/`. Папка додана як folder resource до Copy Bundle Resources target SATHomeiOS. `UIAppFonts` реєструє два локальні файли. Мережеве завантаження в застосунку відсутнє.

Базові PostScript-імена variable fonts — `NunitoSans-12ptExtraLight` і `Montserrat-Thin`; це імена файлів шрифтових сімейств, а не ваги елементів UI. Код явно встановлює `wght=700/400/600`. Для Nunito Sans також зафіксовані `wdth=100`, `opsz=12`, `YTLC=500`, як у Figma. CoreText може не повертати осі, рівні default: тести враховують значення з опису осей.

Старий Inter більше не реєструється та не використовується Swift-кодом. Його історичні файли залишені поза ресурсами target; існуючий HTML-ескіз у `work/` має власне посилання на сімейство Inter і не є інтерфейсом iOS.

## Змінені ділянки

| Файл | Зміна |
| --- | --- |
| Views/SATComponents.swift | Десять токенів, масштабування, обидва стилі кнопок, назва пристрою, статуси, навігація; адаптація identity card для великого тексту |
| Views/RootView.swift | Основний текст Montserrat 16 замість Inter 15 |
| Views/HomeView.swift | HomeTitle / Section / Device / Body / Button; переноси; окремий рядок Dev console і одна колонка карток на accessibility-розмірах |
| Views/AddDeviceScreen.swift | Navigation 20, ScreenTitle 24, Device 16, Caption 12; стилізація власного порожнього стану |
| Views/DeviceDetailsScreen.swift | Device / Section / Body / Caption, форма дому, кнопки й навігація |
| Views/DataExchangeScreen.swift | Назва пристрою, секція повідомлень, текст, статуси; HEX-ввід зберігає системний monospace |
| Views/DevConsoleScreen.swift | Текст форми й кнопки; адаптивний заголовок без переносу слова посередині на accessibility-розмірах |
| Views/Services.swift | Власні заголовки, статуси, кнопки та адаптивна сітка дій; UUID залишається monospace |
| Info.plist; SATHomeiOS.xcodeproj/project.pbxproj | Реєстрація й включення шрифтових ресурсів |
| SATHomeiOSTests/TypographyTests.swift | Реєстрація, осі, відповідність стилів, glyph fallback, Dynamic Type, ізольовані знімки HOME і кнопок |
| SATHomeiOSUITests/TypographyUITests.swift | Перевірка доступних екранів у трьох мовних налаштуваннях і двох масштабах тексту |

HEX, UUID, IP та технічний журнал зберігають системний monospace. Дати в технічному журналі й системні діалоги/символи залишені в системному оформленні. Декоративний SAT у product placeholder залишається написом усередині тієї самої геометрії, не масштабується як читабельний текст і прихований від accessibility. Графічний логотип відкладено до ітерації 18.

Metric 32 готовий як токен, але поточні екрани не показують реальних температури/потужності; вигадані вимірювання не додані.

## Межі змін

BLE, TCP, формат SAT, права доступу, схеми, номер збірки, збереження дому та локалізації не змінені. Дані фізичного телефона не скидалися; застосунок на ньому в межах перевірки типографіки не перезапускався. Figma й Confluence використані тільки для читання.

## Перевірки та обмеження

Статус: реалізовано; доступні перевірки пройдено. Повне апаратне приймання DDET/DATA ще потрібне.

| Перевірка | Результат |
| --- | --- |
| Debug, iPhone 16 Simulator 26.3.1, app + test targets | Успішно; тести збирали фінальний код |
| Debug, Olena’s iPhone, app build | Успішно після останньої правки; запуск/встановлення на телефон не виконували |
| Release, iPhone 16 Simulator, app build | Успішно після останньої правки |
| Повний unit-прогін | 31/31 записів RunSomeTests пройдено, включно з параметризованими тестами транспорту та сімома TypographyTests |
| Повтор TypographyTests після уточнення способу знімання HOME | 7/7 пройдено; фінальний saved HOME тест після адаптації List повторно 1/1 |
| UI, iPhone 16 | 6/6 typography-прогонів uk/en/ru × стандартний/максимальний текст; 2/2 попередні UI smoke тести |
| UI, iPhone SE 3 | 6/6 typography-прогонів uk/en/ru × стандартний/максимальний текст |
| Фінальний український максимальний текст | Повторно 1/1 на кожному симуляторі після виправлень HOME/DEV; перевірені кінець абзацу HOME над footer, валідація токена й порожній журнал |
| Вміст Debug-iphoneos і Release-iphonesimulator app bundles | Обидва TTF та обидві OFL присутні; UIAppFonts містить два правильні шляхи; версія залишилася 1.0 (2) |
| Git whitespace check | git diff --check та git diff --cached --check без зауважень |

Нативні шрифтові перевірки підтвердили сімейства, реєстрацію, ефективні ваги й осі, базові розміри, масштабування всіх десяти токенів та відсутність fallback для `Ґґ Єє Іі Її`, трьох варіантів апострофа, °C, кВт, латиниці й російських символів. У першому тесті осей виправлено перевірку default-значень: CoreText закономірно не включає їх у словник активних відхилень; це не дефект шрифту.

Огляд знімків виявив переноси посередині слів у кнопці Dev console, описі консолі й назві пристрою в List на великому тексті. Виправлено компонування; фінальні знімки підтверджують переноси цілими словами. Максимальний текст не обрізається фіксованою висотою кнопок; довгі екрани читаються прокручуванням. Системний navigation chrome сам визначає доступну висоту й масштаб.

### Артефакти

- [Покажчик UI-знімків і точні xcresult-джерела](../Sandbox/Artifacts/Typography-I17/README.md): 26 PNG і 26 accessibility hierarchies, HOME / ADD / DEV на обох симуляторах.
- [Збережений HOME, Grid, 375 pt, стандартний текст](../Sandbox/Artifacts/Typography-I17/Components/HOME-saved-375-grid-standard.png).
- [Збережений HOME, List, 375 pt, максимальний текст, після прокручування](../Sandbox/Artifacts/Typography-I17/Components/HOME-saved-375-list-AX5-bottom.png).
- [DDET identity card, максимальний текст](../Sandbox/Artifacts/Typography-I17/Components/DDET-identity-component-AX5.png).
- [Обидва типи кнопок, enabled, максимальний текст](../Sandbox/Artifacts/Typography-I17/Components/Buttons-enabled-AX5.png); [disabled](../Sandbox/Artifacts/Typography-I17/Components/Buttons-disabled-AX5.png).

Папка Components містить ще 18 PNG: збережений HOME із довгою назвою у List/Grid на ширинах 375/393 pt, стандартний/максимальний текст і нижні картки після прокручування; identity card та обидва типи кнопок у двох масштабах і двох enabled-станах. Це нативні рендери наявних представлень з ізольованими даними тесту, а не фізичний onboarding. ImageRenderer не відображає вміст ScrollView, тому HOME знімається через UIHostingController; тест перевіряє, що знімок містить текстовий контент. Порожні початкові спроби рендера не залишені як фінальні артефакти.

Останні xcresult: повний unit — `Test-SATHomeiOS-Debug-2026.12.21_20-45-41-+0200.xcresult`; TypographyTests — `20-47-47`; фінальний saved HOME — `20-50-07`. Повні логи й шляхи збірок збережені нижче в покажчику артефактів. Повторний запуск відтворюється тестами репозиторію.

Поточні нові українські написи HOME/ADD/DEV не мають перекладів en/ru в String Catalog. Запуск з цими мовами перевіряє реальну поведінку fallback і компонування; це не підтвердження готової англійської/російської локалізації. Каталоги не редагувалися за вимогою завдання.

Реальні DDET/DATA зі станами підключення, надсилання, прийому та розриву потребують SAT-пристрою. Без залізяки не заявляємо їх наскрізну перевірку. Компоненти й стилі в коді оновлені; фізичний BLE-прогін залишиться окремою ручною перевіркою.

Також не перевірені наскрізно форма створення дому, legacy Services на фізичному пристрої, Dev console з реально підключеним ПК, keyboard/HEX-ввід на фізичному телефоні, iOS 18.2 та VoiceOver. Компонентний знімок identity card не підміняє повний DDET. Перед наступною передачею зміненої збірки embedded підвищити CFBundleVersion за правилом SC-002.
