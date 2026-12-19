# SAT Home — підсумок п’ятої ітерації

**Дата:** 10.12.2026  
**Проєкт:** SAT Management  
**Платформи:** iOS / Android  
**Призначення:** історія рішень і передача контексту до шостої ітерації. Це не дубль актуальної специфікації Confluence.

## 1. Результат ітерації

П’яту ітерацію закриваємо на рівні функціональної документації та статичного дизайну. Користувачка переглянула макети й погодила їх без суттєвих зауважень («нібито все ок»). Інтерактивний прототип не є умовою закриття. Реалізація застосунку, перевірка на обладнанні та production security contract не завершені й не підтверджені цим підсумком.

- Додано керування кількома домами: Current Home, створення, перейменування, видалення, перемикання.
- Розширено DDET: незалежне BLE-з’єднання, Identify Device (Ping), Add Device to Home, Rename Device.
- Описано спільні Home / Device Data Model та правила Local-first / Cloud Synchronization.
- Актуалізовано HOME, ADD, HMAN, DDET, App Navigation, Design System та BLE Discovery.
- Оновлено Figma; статичні макети погоджено для продовження роботи.
- Очищено Confluence від історії ітерацій, історичних номерів версій у назвах, застарілих статусів і задач із синхронізації. Перевірено всі 12 сторінок простору після змін. Вбудована історія Confluence не видалялася.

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
- Feature IDs: HOME-001 Saved Devices, HOME-002 Add Device Navigation, HOME-003 Saved Device Selection, HOME-004 Current Home & Switch Home, HOME-005 Home Management Navigation.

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

CurrentHomeStore зберігає currentHomeUID як локальну preference; HomeRepository та DeviceRepository володіють persisted records і валідацією. На старті відновити валідний вибір; prefs та DB не мають спільної транзакції, потрібна recovery-логіка. DB error не прирівнювати до empty DB.

### Local-first та Cloud Synchronization

- iOS Core Data + UserDefaults; Android Room + Preferences DataStore. Credentials — Keychain/Keystore та захищене сховище. Discovery/connection — in-memory snapshots. UI читає локальну БД для списків, не вважає її авторитетом технологічного стану.
- Локальне керування домами й metadata не залежить від інтернету/акаунта. Фізична автоматика, захисти та алгоритми опалення працюють автономно без телефону і Cloud. Один логічний Coordinator на Home. Device Core є власником технологічного стану; команда застосована лише після підтвердження.
- Для нового телефону потрібна майбутня серверна синхронізація: User, Home, HomeMember (roles/access), Device membership mirror, стабільний HomeUID, shared metadata. Current Home — per-phone preference. Новий телефон відновлює лише синхронізовані/прив’язані дані після авторизації; відновлення списку не дорівнює відновленню credentials або новому фізичному onboarding.
- Запропонований future sync: durable outbox, atomic local change + operation ID/base revision/account scope, idempotency, cursor/delta/snapshot, tombstones, explicit conflict handling; не використовувати blanket last-write-wins для membership/access/deletion. Не відновлювати видалене застарілим snapshot. Не виконувати автоматично відкладені технологічні команди після повернення мережі. Local-only Home не створює cloud outbox до явної прив’язки.
- Деталі cloud API, metadata authority, roles, onboarding credentials, recovery, schema migrations — відкриті; опис не підтверджує реалізований backend.

## 8. Figma: результати та посилання

**Файл:** [SAT-Systems — Current Screens](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-3). Палітра чорний/білий/червоний (приклад red #C9232C), Inter, редаговані Figma-компоненти. Приклади назв і зображення-заглушки не є затвердженим Product Catalog.

Після вичерпання Starter MCP-ліміту користувачка придбала Professional Full seat (monthly, $20 до можливих податків); доступ підтверджено. Після технічних помилок повторно перевірено збереження та успішно внесено зміни. Не створювати новий Figma-файл для наступної ітерації.

| Макет | Посилання |
|---|---|
| SPLASH-001 | [17:7](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-7) |
| HOME Saved Devices | [17:10](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=17-10) |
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

## 9. Що залишається відкритим

- Інтерактивний Figma Prototype: не налаштований/не підтверджений, не блокує перехід до наступної ітерації. Якщо знадобиться, налаштувати після узгодження змін HOME.
- Детальний UX окремих помилок HOME, відсутніх/застарілих даних, доступності, Info та offline states. Уточнити Product Catalog і реальні зображення.
- Фінальний технічний BLE/GATT контракт, Ping capability/permissions, membership/authentication, Setup Secret/QR, фізичне provisioning, Coordinator, Membership Reset і Wi-Fi/LAN/Cloud API; перевірка на фізичному обладнанні (зокрема discovery, 2–3 одночасні BLE-з’єднання, callback behavior, timeout/reconnect).
- Остаточні name limits/normalization/fallback, auto-select нового Home, recovery, offline права й cloud sync; не перетворювати пропозиції на затверджені вимоги без погодження.
- Project instructions: необхідне ручне додавання постійного правила Confluence, якщо його ще не додано.
- Не проводилася повна матриця UI/state combinations, локалізованих макетів, інтерактивних переходів і функціональних тестів. У макетах можливі точкові UX-уточнення після реалізації.

## 10. Точка входу до шостої ітерації

**Починаємо з HOME — Home Screen.** Користувачка повідомила, що має нові ідеї для домашнього екрана; їх зміст ще не описано. Не вигадувати їх наперед.

1. На початку нового чату прочитати цей файл і відкрити актуальну сторінку HOME в Confluence та Figma HOME-001-S01/S02 і selector, а також Home Data Model / Device Data Model / App Navigation за необхідності.
2. Обговорити нові ідеї користувачки та визначити, що зміниться у UX, функціональних правилах, даних і локалізації. Зберігати Current Home, підтверджене membership, local autonomy та naming policy, якщо нові погоджені рішення їх явно не змінюють.
3. Оновити HOME і залежні сторінки **на місці**; без історії ітерацій у Confluence. Оновити існуючі Figma-макети/компоненти та посилання, не створювати дублікати без потреби.
4. Перевірити результат на відповідність актуальній специфікації та погодити дизайн. Історію змін зберегти в новому чаті та наступному підсумковому Markdown.

**Робочий статус:** п’ята ітерація закрита для документації та статичного дизайну. Наступна — розвиток HOME.
