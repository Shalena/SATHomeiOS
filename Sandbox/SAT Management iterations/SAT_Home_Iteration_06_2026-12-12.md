# SAT Home — знімок шостої ітерації

**Дата знімка:** 12.12.2026  
**Проєкт:** SAT Management  
**Платформи:** iOS / Android  
**Призначення:** самодостатній контекст для сьомої ітерації; історія рішень, а не заміна актуальної специфікації Confluence.

## 1. Результат шостої ітерації

Користувачка погодила дизайн двосегментного перемикача List / Grid і дозволила оновлення. Після публікації документації та макетів погодила також створення клікабельного Figma Prototype на окремій сторінці того самого файлу. Зміни збережено. Остаточне ручне проходження прототипу в браузері та підтвердження доступу колеги не зафіксовано. Розробку iOS/Android, BLE/embedded/backend реалізацію й тести обладнання ця ітерація не підтверджує.

- HOME-006 — Device Display Mode: List View (default) і Grid View, локальне збереження вибору.
- Збережено вихідний Grid View, додано List View і компонент Device / Saved row; порожній стан без перемикача.
- Оновлено HOME, Design System та Data Persistence & Cloud Synchronization у Confluence; інші сторінки не переписувалися без необхідності.
- Створено сторінку Interactive Prototype: 45 фреймів, 130 переходів типу NODE, 34 фрейми досяжні з основного старту за структурним аудитом; не знайдено невалідних destination IDs.
- Основні статичні макети залишено на Current Screens; права доступу не змінювалися.

Нижче розділи 2–8 переносять базовий контекст п’ятої ітерації з файлу `SAT_Home_Iteration_05_2026-12-10(2).md`, з точковими змінами щодо HOME-006. Це не повторний аудит усіх архітектурних контрактів: попередні відкриті питання залишаються відкритими. Нові рішення та фактичний стан прототипу деталізовано у розділах 9–12.

## 2. Постійні правила ведення проєкту (обов’язкові для наступних чатів)

**Confluence — Single Source of Truth для поточної специфікації, а не архів.**

- Лише актуальні вимоги, моделі, правила, контракти, локалізація, поточні Figma-посилання, Acceptance Criteria та Open Questions.
- Не додавати Iteration N, історичні версії документації, changelog, звіти про виконані зміни, історію погодження або попередні варіанти вимог.
- При зміні вимоги замінювати попередню актуальною. Не нашаровувати історичні доповнення.
- Не змінювати сталі назви сторінок, Feature IDs, State IDs та Rule IDs без необхідності. Не використовувати номери ітерацій/версій документації у заголовках сторінок. Технічні версії (Format Version, Protocol Version, firmware, API, schema migrations) залишаються, коли мають значення для реалізації.
- Структура: Screen → Page, Feature → Section, State → Subsection. Документація спільна для iOS та Android. Основна мова — українська, назви фіч і макети Figma — англійською; локалізація UA / EN / RU.
- Історія роботи, причини змін, альтернативи та підсумки ітерацій — у чатах і Markdown-файлах проєкту SAT Management, не в Confluence.
- Після змін перевіряти узгодженість функціональної специфікації, моделей, навігації, локалізації та Figma. Зберігати наявні фрейми та посилання, якщо це можливо.
- Відрізняти погоджену вимогу, запропонований механізм і неперевірену реалізацію. Не вважати макет доказом роботи BLE або авторизації.

Цей принцип також зафіксовано на головній сторінці Mobile App — Functional Specification. Для надійного застосування у нових чатах користувачці варто додати його до Project instructions. Наявність правила в налаштуваннях проєкту не перевірена; асистент не змінював їх самостійно.

## 3. Поточна структура Confluence

| Сторінка | Посилання |
|---|---|
| Mobile App — Functional Specification | [491521](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/491521) |
| HOME — Home Screen | [2850818](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818) |
| ADD — Add Device Screen | [2850847](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847) |
| DDET — Device Details Screen | [2981889](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) |
| HMAN — Home Management Screen | [5210113](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113) |
| App Navigation | [229527](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/229527) |
| Design System | [196837](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/196837) |
| BLE Discovery | [4554753](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4554753) |
| Device Data Model | [4784136](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136) |
| Home Data Model | [5406721](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721) |
| Data Persistence & Cloud Synchronization | [4653060](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060) |
| SAT-Systems — overview | [295034](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/overview) |

Колишні суфікси `v1` у назвах чотирьох архітектурних сторінок прибрано. ID сторінок збережено. Технічний формат BLE Discovery Version 1 залишається чинним.

## 4. Home: ключові рішення

### 4.1. HOME

- З першого запуску існує Current Home; якщо база успішно відкрилася і порожня — створити локальний `My Home` зі стабільним UUID (`HomeUID`). Помилка відкриття бази не означає відсутність домів.
- Кожний Home є окремою логічною групою пристроїв та інфраструктури; фізична система може мати власний Coordinator. Порожній Home валідний без обладнання, акаунта чи інтернету.
- HOME показує лише збережені пристрої Current Home. Доми перемикаються через dropdown, `Manage Homes` відкриває HMAN. При перемиканні не запускається discovery і не надсилаються команди фізичним пристроям.
- ADD відкривається окремо й показує всі знайдені SAT-пристрої, а не лише пристрої поточного дому.
- Feature IDs: HOME-001 Saved Devices, HOME-002 Add Device Navigation, HOME-003 Saved Device Selection, HOME-004 Current Home & Switch Home, HOME-005 Home Management Navigation, HOME-006 Device Display Mode (додано в шостій ітерації).

### 4.2. HMAN

- HMAN-001 Homes List; HMAN-002 Create Home; HMAN-003 Rename Home; HMAN-004 Delete Home; HMAN-005 Back Navigation.
- Список містить назву, кількість пристроїв, Current Home, дії Rename/Delete. Створення одразу генерує HomeUID; порожня Home не потребує сервера.
- **Duplicate Home Names не дозволені** у межах локально доступних домів. Ім’я не є ідентифікатором. Перейменування не змінює UID або зв’язки.
- Видалення погоджено лише для порожнього локального Home без відомих залежностей, незавершеного onboarding чи непідтвердженого членства; обов’язкове підтвердження та повторна перевірка. Не видаляти останній Home. Видалення Current Home потребує вибору іншого валідного дому. Видалення локального запису не є Membership Reset або Factory Reset і не змінює роботу опалення.
- Пропозиції, що потребують остаточного уточнення: автоматичний вибір щойно створеного дому; fallback — найраніше створений дім зі стабільним tie-break; trim, Unicode NFC, case-insensitive, 1–50 символів для назв. Не трактувати ці деталі як остаточно погоджений контракт.

## 5. ADD і BLE Discovery

- ADD-001 Discovery; ADD-002 Force Search; ADD-003 Discovered Device Selection; ADD-004 Back Navigation. Стани: Scanning, Devices Found, No Devices Found.
- Автоматичний цикл до 10 секунд; Force Search після завершення очищає список і запускає новий цикл. Back з DDET зберігає результати та відновлює сканування; Back на HOME припиняє його. Відсутність повторної реклами сама по собі не видаляє запис під час Discovery Session.
- Фільтрація за SAT Management Service UUID `aeb0b7b8-a70d-4e4e-a309-978294303e12`, а не за Local Name. Коректні SAT-пристрої доступні для перегляду DDET незалежно від membership та connectability. Застарілий статус доступності не блокує повторну спробу назавжди.
- DeviceUID — заводський 32-бітний Serial Number, не MAC/UDID/CBPeripheral.identifier. Повтори дедуплікуються за Serial Number; конфлікти ідентичності не зливаються як довірені записи. Однакові Local Name можуть належати різним пристроям.
- Legacy advertising / scan response: 31 байт кожен. SAT Data Format Version 1: 13 байтів, Little Endian. Offset 0 formatVersion; 1–2 Product ID; 3–6 Serial; 7 Flags; 8–9 Home Hint; 10 Protocol Version; 11–12 Reserved. Product ID: class 6 bits / model 10 bits. Local Name ASCII до 8 байтів (наприклад SATheat).
- Flags: bit 0 Claimed; 1 Onboarding Open; 2 Coordinator; 3 Wi-Fi Configured; 4 LAN Available; 5 Fault; 6 Updating; 7 Reserved. Claimed та Onboarding Open взаємовиключні. Home Hint — лише підказка, не доказ приналежності.
- Невідома версія не декодується як v1; кандидат `App update required` неактивний. Некоректні дані, Serial=0 та конфлікт ідентичності не допускаються до onboarding. Неповні дані очікують Service Data. Для v1 приймач приймає щонайменше 13 байтів, ігнорує додаткові байти та Reserved.
- UI-статуси: Ready to add, Setup mode closed, Already added; окремо New connection available, Connection unavailable, Connection availability unknown, Device busy (тільки якщо підтверджено). `Invalid device data` — діагностика, не валідний кандидат.
- Discovery не створює DeviceEntity та не означає членство, з’єднання або авторизацію.

## 6. DDET: ключові рішення

### 6.1. BLE Connection

При відкритті DDET асинхронно запускається BLE-підключення, не блокуючи відображення відомих даних. 4 стани: DDET-003-S01 Connecting, S02 Connected, S03 Connection Failed, S04 Connection Lost. Timeout 15 секунд; Force Connect — явна повторна спроба, без автоматичних повторів. Back повертає до джерела, скасовує/звільняє ресурси; callbacks попередньої спроби не змінюють поточну.

Connection state, discovery membership/connectability та application authorization — окремі поняття. BLE Connected не є доказом дозволу виконувати команди. Device Settings зарезервовано поза поточним scope.

### 6.2. DDET-007 Identify Device (Ping)

- Окрема опційна дія до або після onboarding за наявності дозволеного сеансу та capability; може повторюватися. UI: Identify Device, технічний термін Ping.
- Idle, Identifying (повтор заблоковано), Success (пристрій підтвердив активацію сигналу), Error, Timeout (підтвердження не отримано; не стверджувати, що сигнал не активувався).
- Не створює HomeDevice, не змінює membership/налаштування та не запускає onboarding. Реальна команда, тип сигналу, тривалість, повтор, capability/permissions і timeout потребують embedded-контракту.

### 6.3. DDET-008 Add Device to Home

- Додавання — явна дія користувача, не наслідок BLE Connected або Ping. Current Home існує до discovery. Перед операцією фіксуємо targetHomeUID; не обираємо/створюємо новий дім у цьому flow.
- Доступність: актуальна перевірка ідентичності, стану пристрою, onboarding window, дозволів та інших передумов. Advertising flags не замінюють підтвердження або авторизацію. Пристрій, що належить іншому дому, не перепризначається автоматично.
- Unavailable, Idle, Adding, Success, Error, UnknownResult, PersistenceError. Успіх лише після підтвердженого durable membership на фізичному пристрої та локального commit; після цього пристрій відображається на HOME відповідного дому. Add зникає, Rename стає доступним за правами.
- UnknownResult: Check Device Status, перевірити результат; не повторювати claim автоматично. PersistenceError: Retry Save, відновлювати локальний запис без повторного фізичного claim. Під час Adding блокувати повтор. Back не є відкатом фізичної операції; потрібне відновлення pending state.
- Фізичний пристрій має зберігати HomeUID у nonvolatile memory після підтвердженого onboarding; не потребує назви дому, Current Home або Custom Name для автономної роботи. Реальний membership/authentication/GATT contract ще відкритий.
- QR, Setup Secret, реальна авторизація, Wi-Fi Provisioning відкладені. MockOnboardingService припустимий для мобільної розробки/тестів, але не є production-авторизацією.
- Після успіху залишатися на DDET — поточна дизайн-пропозиція; остаточний navigation/recovery UX відкритий.

### 6.4. DDET-009 Rename Device

- Доступно лише для підтвердженого збереженого HomeDevice за наявності прав. Редагується тільки `customName`; Local Name, Product ID, DeviceUID, HomeUID не редагуються.
- Дія біля назви (у погодженому макеті компактна Edit замість початкової іконки Pencil); діалог попередньо заповнений displayName, Save/Cancel, помилки валідації та збереження. При успіху оновити HOME та DDET, при помилці залишити попередню назву. Окремого success screen не потрібно.
- Custom Names унікальні в межах одного Home; однакові заводські назви або однакові Custom Names у різних домах допустимі. Перевіряти атомарно в repository, виключаючи поточний DeviceUID. Запропоновано trim/NFC/case-insensitive, 1–50 символів; точний контракт валідації відкритий. Offline rename без активного BLE — запропонований UX за умови прав. Reset to Default Name — відкрите питання.

## 7. Моделі даних і storage ownership

### Device Data Model

`Device`: deviceUID UInt32, productID UInt16, localName String?, productName String? (каталог), customName String?, homeUID UUID?, addedAt Date?, lastSeenAt Date?, discovery snapshot (runtime). Для нового HomeDevice customName=nil. Не копіювати заводську назву в customName.

**displayName = customName ?? localName ?? productName ?? localized generic name** (непорожні валідні значення). Local Name з advertising — default, не комерційна назва. Product Name та зображення походять із Product Catalog; customName доступне з дозволеного запису. `homeUID=nil` у runtime не доводить, що пристрій unclaimed.

DeviceDiscoverySnapshot: formatVersion, flags, homeHint, protocolVersion, RSSI, connectability, observedAt. Connection state окремий. Не перезаписувати customName/Home relation advertising-даними.

Core Data: DeviceEntity — deviceUID Int64 unique (unsigned UInt32 range), productID Int32 (UInt16 range), localName optional, customName optional, addedAt, lastSeenAt optional, home required To One. Room: відповідні Long/Int, UUID FK, timestamps, unique DeviceUID. Product/displayName derived; scan/runtime flags не є постійним membership.

### Home Data Model

`Home`: homeUID UUID, name, createdAt, updatedAt, devices [Device]. Domain Device посилається на HomeUID без рекурсивного Home object. Core Data HomeEntity: UUID unique, name unique в нормалізованому scope, timestamps, devices To Many 0..N, inverse DeviceEntity.home, Deny delete. Room: HomeUID PK, DeviceEntity.homeUID indexed required FK, restrict delete. Не зберігати JSON-масив devices у HomeEntity і не дублювати FK окремим scalar у Core Data.

CurrentHomeStore зберігає currentHomeUID як локальну preference; окрема локальна UI preference `deviceDisplayMode` зберігає List/Grid (default list, спільна для всіх Home на конкретному телефоні); HomeRepository та DeviceRepository володіють persisted records і валідацією. На старті відновити валідний вибір; prefs та DB не мають спільної транзакції, потрібна recovery-логіка. DB error не прирівнювати до empty DB.

### Local-first та Cloud Synchronization

- iOS Core Data + UserDefaults; Android Room + Preferences DataStore. Credentials — Keychain/Keystore та захищене сховище. Discovery/connection — in-memory snapshots. UI читає локальну БД для списків, не вважає її авторитетом технологічного стану.
- Локальне керування домами й metadata не залежить від інтернету/акаунта. Фізична автоматика, захисти та алгоритми опалення працюють автономно без телефону і Cloud. Один логічний Coordinator на Home. Device Core є власником технологічного стану; команда застосована лише після підтвердження.
- Для нового телефону потрібна майбутня серверна синхронізація: User, Home, HomeMember (roles/access), Device membership mirror, стабільний HomeUID, shared metadata. Current Home — per-phone preference. Новий телефон відновлює лише синхронізовані/прив’язані дані після авторизації; відновлення списку не дорівнює відновленню credentials або новому фізичному onboarding.
- Запропонований future sync: durable outbox, atomic local change + operation ID/base revision/account scope, idempotency, cursor/delta/snapshot, tombstones, explicit conflict handling; не використовувати blanket last-write-wins для membership/access/deletion. Не відновлювати видалене застарілим snapshot. Не виконувати автоматично відкладені технологічні команди після повернення мережі. Local-only Home не створює cloud outbox до явної прив’язки.
- Деталі cloud API, metadata authority, roles, onboarding credentials, recovery, schema migrations — відкриті; опис не підтверджує реалізований backend.

## 8. Figma: результати та посилання

**Файл:** [SAT-Systems — Current Screens](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-3). Палітра чорний/білий/червоний (приклад red #C9232C), Inter, редаговані Figma-компоненти. Приклади назв і зображення-заглушки не є затвердженим Product Catalog.

У п’ятій ітерації після вичерпання Starter MCP-ліміту користувачка придбала Professional Full seat; актуальний тариф і ціна в шостій ітерації не перевірялися. Після технічних помилок повторно перевірено збереження та успішно внесено зміни. Не створювати новий Figma-файл для наступної ітерації.

| Макет | Посилання |
|---|---|
| SPLASH-001 | [17:7](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-7) |
| HOME Saved Devices / Grid View (HOME-006-S02) | [17:10](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-10) |
| HOME List View (HOME-006-S01) | [41:643](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=41-643) |
| HOME No Saved Devices | [17:14](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-14) |
| HOME Selector Open | [25:140](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=25-140) |
| HMAN — 8 state frames | [25:162](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=25-162) |
| ADD Scanning | [17:20](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-20) |
| ADD Devices Found | [17:23](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-23) |
| ADD No Devices Found | [17:25](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-25) |
| ADD — 9 discovery row examples | [37:524](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=37-524) |
| DDET Connecting | [17:29](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-29) |
| DDET Connected / Identify & Add Idle | [17:35](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-35) |
| DDET Connection Failed | [17:41](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-41) |
| DDET Connection Lost | [17:47](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-47) |
| DDET — 16 additional state frames | [33:202](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=33-202) |

DDET додаткові фрейми (ID; повні посилання — у DDET Confluence): Identify 34:222, 34:269, 34:314, 34:359; Add 34:404, 34:451, 34:498, 34:545, 34:592, 34:639; Rename 34:686, 34:742, 34:798, 34:854, 34:910, 34:955. Разом 20 DDET-макетів, включно з чотирма вихідними. Перевірено збереження, збереження початкових ID, текстові стани, Inter і межі основних елементів. Нова секція DDET та ADD rows візуально перевірені. Зміни HOME/ADD naming внесені в існуючі компоненти й інстанси (Bedroom як приклад customName, SATheat/SATplug/SATrelay як демонстраційні назви). Не трактувати візуальні стани кнопок як тест реальної функціональності.

Figma має секції з історичними назвами `Iteration 5` (HMAN, DDET, Discovery Row States); правило відсутності історичних назв стосується Confluence. У Confluence посилання відображають актуальні назви без номерів ітерацій. Якщо потрібна чиста структура самої Figma, перейменувати секції на функціональні назви окремо, не змінюючи ID.

## 9. HOME-006 — Device Display Mode (нова фіча)

### 9.1. Погоджений UX і функціональні правила

| ID | Назва | Умова |
|---|---|---|
| HOME-006 | Device Display Mode | Є збережені пристрої Current Home |
| HOME-006-S01 | List View | Один пристрій у рядку, компактне зображення ліворуч, displayName і S/N праворуч, chevron |
| HOME-006-S02 | Grid View | Дві плитки в рядку, збільшене зображення над displayName і S/N |

- Обидва режими — підстани HOME-001-S01 (Saved Devices Available), не окремі navigation destinations застосунку. HOME-001-S02 (No Saved Devices) залишається без перемикача. HOME-004-S01 (Home Selector Open) може відкриватися поверх будь-якого режиму.
- Перемикач праворуч від Saved devices: List та Grid іконки постійно видимі за непорожнього списку. Активна — біла на червоному SAT; неактивна — темна на білому. У макеті сегменти 44 × 44. Видимих текстових підписів немає.
- List за замовчуванням. Перемикання миттєве, без повторного завантаження, discovery/BLE scan, зміни membership, технологічних команд або зміни navigation stack. Tap активної іконки нічого не змінює.
- Однакові записи, порядок, displayName, S/N і DeviceUID у двох режимах. Недоступні пристрої залишаються в списку. Tap рядка/плитки → DDET відповідного DeviceUID. Вертикальне прокручування за потреби.
- Режим зберігається після перезапуску, повернення на HOME, перемикання Current Home. Порожній список не скидає preference. Default list для відсутнього/невалідного значення.
- `deviceDisplayMode`: `list` / `grid`, per-phone UI preference, одна для всіх домів. iOS UserDefaults; Android Preferences DataStore; без Cloud Sync/outbox і змін HomeEntity/DeviceEntity.
- VoiceOver/TalkBack: локалізовані accessibility labels і selected state. Вимога не покладатися лише на колір зафіксована в документації; її реальне виконання ще не протестовано.

| Rule ID | Вимога |
|---|---|
| HOME-006-R01 | Показувати обидва сегменти праворуч від Saved devices за наявності пристроїв; приховувати в empty state |
| HOME-006-R02 | List — один рядок, Grid — дві плитки; однакові дані, порядок, DeviceUID |
| HOME-006-R03 | Змінювати лише layout, без завантаження, scan, membership або технологічних змін |
| HOME-006-R04 | Локальне збереження вибору між запусками та Home; default list |
| HOME-006-R05 | Локалізовані accessibility labels, ознака вибраного стану, не лише колір |

### 9.2. Локалізація

| Key | UA | EN | RU |
|---|---|---|---|
| `home.display_mode.list` | Список | List view | Список |
| `home.display_mode.grid` | Плитки | Grid view | Плитки |

Ці ключі для accessibility labels. Наявні ключі Saved devices, Add device, Home Management не змінено.

### 9.3. Acceptance Criteria

- На першому запуску без preference — List; tap Grid, tap List змінюють лише представлення.
- В обох режимах однакові дані, порядок, ідентичність; сканування не запускається через перемикання.
- Після перезапуску та перемикання Home обраний режим відновлюється; empty state не показує перемикач, але зберігає preference.
- VoiceOver/TalkBack повідомляють назву сегмента й активний стан.
- Рядок/плитка ведуть до відповідного DeviceUID, незалежно від поточної доступності.

### 9.4. Confluence — фактичні зміни

| Сторінка | Версія, підтверджена після запису | Зміст |
|---|---|---|
| [HOME](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818) | 9 | Feature, main flow, правила, стани, переходи, acceptance, локалізація, implementation guidelines, Figma links |
| [Design System](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/196837) | 8 | List/Grid, компоненти та розміри, switch, посилання |
| [Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060) | 3 | Локальна UI preference, без cloud sync |

Версії тут — історичні метадані handoff, не частина назв або вимог Confluence. HTML редагувався зі збереженням макросу TOC і наявних ID. HOME перечитано після публікації; для залежних двох сторінок отримано підтвердження успішної публікації. App Navigation і Mobile App — Functional Specification перевірено на очевидні конфлікти щодо плиток, без змін. Нові сторінки Confluence не створювалися. Повний повторний аудит усіх 12 сторінок у шостій ітерації не проводився.

### 9.5. Figma — статичні макети

| Об'єкт | Node ID / посилання |
|---|---|
| List View, новий | [41:643](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=41-643) |
| Grid View, існуючий HOME-001-S01 | [17:10](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-10) |
| Empty state, без змін | [17:14](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-14) |
| Home Selector Open, оновлений фон Grid | [25:140](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=25-140) |
| Device / Saved row, новий компонент | [41:655](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=41-655) |
| Device / Saved tile, існуючий | [17:63](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-63) |

Компонент Saved row 342 × 82 адаптовано з Discovered row, прибрано discovery membership/connectability. Tile 156 × 168 збережено. Іконки взято з доступних бібліотек і перевизначено кольори для SAT; після візуального виправлення обидва основні фрейми перевірено скриншотами. Дані в них: Bedroom (S/N 10001) і SATplug (S/N 10002), SAT placeholder. Вихідні посилання не змінені. List View знаходиться внизу контейнера Current Screens, а не поряд із початковим HOME; за потреби впорядкувати координати без зміни ID.

## 10. Figma Interactive Prototype

**Посилання для демонстрації:** [SAT Home — Interactive Demo](https://www.figma.com/proto/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?page-id=43%3A608&node-id=43-609&starting-point-node-id=43%3A609&scaling=scale-down)

**Редактор:** [Interactive Prototype](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=43-608), page ID `43:608`. Flow start `43:609` (SPLASH-001), назва `SAT Home — Interactive Demo`.

### 10.1. Чому окрема сторінка

Перший тест переходу між вкладеними фреймами Current Screens відхилено API Figma: NAVIGATE потребує різних верхньорівневих фреймів на одній сторінці. Тому створено окрему сторінку в тому самому файлі та скопійовано 36 існуючих екранів як редаговані top-level frames, не змінюючи вихідні ID. Додано 9 демонстраційних фреймів. Current Screens і Confluence залишаються джерелами статичного дизайну та вимог; Interactive Prototype — похідна демонстрація. При наступних змінах синхронізувати копії та переходи окремо; вони не оновлюються автоматично від змін вихідного фрейму.

### 10.2. Демонстраційні сценарії та стартові точки

| Сценарій | Основні prototype node IDs |
|---|---|
| Splash → HOME List | 43:609 → 43:1896 |
| HOME List ↔ Grid | 43:1896 ↔ 43:617 |
| Bedroom / SATplug details | 43:1797 / 45:618 |
| Home selector List / Grid | 45:544 / 43:924 |
| Apartment (empty), Country House | 45:571 / 45:587 |
| Add device → scanning → devices found | 43:664 → 43:684 |
| SATheat connection / connected | 43:744 → 43:788 |
| Identify → success | 43:1127 → 43:1172 |
| Add → added | 43:1352 → 43:1397 |
| Rename device → demo name → saving → renamed | 43:1577 → 43:1841 → 43:1687 → 43:1797 |
| My Homes | 43:965 |
| Create Home → demo valid name → home created | 43:1022 → 45:699 → 45:739 |
| Rename Country House → demo valid name → renamed | 43:1059 → 45:710 → 45:775 |
| Delete empty Apartment → confirmation → list | 43:1096 → 45:811 |
| Delete unavailable (Country House) | 43:1112 |

### 10.3. Межі перевірки та відомі недоліки

- Підтверджено збереження flow start і 130 NODE-переходів, 45 фреймів, 34 досяжні з основного старту, 0 невалідних destination IDs. Дії BACK існують окремо й не входять до цього підрахунку. Це структурний аудит, не end-to-end проходження Present.
- 11 фреймів не досяжні з основного flow за аудитом: вихідна копія HOME empty (доступна окрема demo-копія Apartment), ADD No Devices Found, DDET Connection Lost, HMAN Load Error, Identify Error/Timeout, Add Error/UnknownResult/PersistenceError, Rename Device Validation Error/Save Error. Вони залишаються в файлі для майбутньої демонстрації/окремих flow. Після перенаправлення полів на успішні демонстрації деякі HMAN validation paths також потребують повторного аудиту; остаточний аудит повернув лише підсумкову кількість, а не список недосяжних фреймів.
- Прототип сценарний, не stateful застосунок: введення назв імітується натисканням на поле і переходом до наперед заповненого фрейму; Demo Home та Weekend House — приклади, не введення довільного тексту. Успішні зміни в окремих фреймах не гарантують глобального оновлення всіх інших екранів.
- Деякі Back ведуть до фіксованих екранів, можуть не зберігати вихідний режим/дім. Перемикання домів і всі комбінації режимів не повністю змодельовані. Country House — приклад, його рядки та switch не підключені; для SATplug не підключено Identify/Rename. Не трактувати demo як повну перевірку HOME-006 чи інших acceptance criteria.
- Demo timeout для Splash 2 s, scanning 2 s і connecting/identifying/adding/saving 1 s задавалися для презентації; не замінюють реальні контракти (scan до 10 s, connection 15 s тощо). Реальний час у Present не перевірено.
- Info і Device Settings не реалізовано. Реального BLE, бази, авторизації, hardware Ping, cloud, persistence, permission handling немає. Демонстраційні переходи не затверджують технічні рішення або фінальну навігацію після onboarding.
- Посилання proto сформовано з перевірених file/page/start IDs, але фактичне відкриття в браузері та поведінку на телефоні не перевірено. Права Share/Team не змінювалися, запрошення не надсилалися.

### 10.4. Як передати колезі

У Figma відкрити Interactive Prototype → Present → Share prototype → Copy link. Перевірити доступ конкретної людини або дозволений доступ за посиланням згідно з політикою команди. Для перегляду/коментарів та клікабельного прототипу достатньо View seat; Dev/Full потрібні лише за відповідними задачами та можуть бути платними. Фактичні права і тариф перевірити у Figma, не змінювати їх автоматично. Для запрошення у Team: Figma Files → Team → All folders → Share/Invite by email (інтерфейс залежить від плану). Окремо перевірити доступ до SAT-Systems. Для передачі зовнішній людині не відкривати весь Team, якщо достатньо доступу до одного прототипу.

## 11. Відкриті питання після шостої ітерації

- Ручний smoke test Present (desktop/mobile, інший View-користувач); перевірити старт, усі погоджені переходи, Back, доступ за посиланням. Не обов'язково блокувати подальшу роботу над функціональною специфікацією.
- За потреби доробити прототип до послідовної stateful демонстрації (режим/дім/дані, помилки, введення, всі доступні пристрої); тримати його синхронним з Current Screens, а не перетворювати на окрему специфікацію.
- Реальна UI preference, доступність (selected state, ознака активності не лише кольором), dynamic text/scroll, довгі назви та локалізовані макети потребують перевірки в iOS/Android.
- Детальний UX Info, помилок HOME, stale/offline data, Product Catalog і реальні зображення залишаються відкритими.
- Фінальний BLE/GATT, Ping, membership/authentication, QR/Setup Secret, provisioning, Coordinator, Membership Reset, Wi-Fi/LAN/Cloud API, перевірка на обладнанні (зокрема одночасні BLE-з'єднання, timeout/reconnect) залишаються відкритими.
- Name limits/normalization/fallback, auto-select нового Home, recovery, offline permissions і cloud sync — не вважати остаточно погодженими без уточнення.
- Project instructions: наявність постійного правила Confluence не перевірена; не змінювати без дозволу.

## 12. Точка входу до сьомої ітерації

**Scope сьомої ітерації ще не задано.** Не вигадувати нову фічу наперед. Прочитати цей знімок та за потреби `SAT_Home_Mobile_Project_Guide.md` (архітектурна основа, не фінальний API). Якщо є розбіжності, перевірити актуальну Confluence і погодити з користувачкою; не мовчки переписувати попередні рішення.

1. Почати з нової задачі користувачки, перевірити актуальні Confluence/Figma сторінки, яких вона стосується.
2. Узгодити UX/flow, state IDs, rules, localization, data contracts та відкриті питання. HOME-006 вже погоджено; не обговорювати його заново без потреби.
3. Оновити на місці Confluence (single source of truth) і Current Screens. Зберігати IDs, посилання та архітектурні інваріанти. Не створювати зайві файли/сторінки.
4. Якщо зміни зачіпають клікабельний сценарій, синхронізувати відповідні фрейми Interactive Prototype та перевірити links/flow. Не створювати новий прототип-файл без потреби.
5. Зберегти підсумок сьомої ітерації в окремому Markdown. Не додавати історію ітерацій у Confluence.

**Робочий статус:** шоста ітерація завершена на рівні погоджених вимог HOME-006, публікації документації, статичного дизайну та створення сценарного прототипу. Ручне тестування прототипу й реалізація застосунку залишаються окремими задачами.

**Джерела знімка:** файл підсумку п’ятої ітерації (перенесений контекст), рішення та фактичні результати операцій Confluence/Figma у чаті шостої ітерації. Стан зовнішніх систем після останніх підтверджених операцій спеціально повторно не перевірявся на дату знімка.
