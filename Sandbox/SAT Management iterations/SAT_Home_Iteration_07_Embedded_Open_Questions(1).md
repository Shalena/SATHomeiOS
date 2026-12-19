# SAT Home — Відкриті питання · Ітерація 7

13 грудня 2026 · 19 відкритих питань · Mobile та Embedded

Для першого обговорення пропонуємо EMB-009 (реєстр), EMB-005 (створення дому) та EMB-015–017 (видалення). Робочі правила MVP описують очікування мобільного застосунку. Потрібно підтвердити можливості прошивки, сигнали успіху й поведінку при втраті зв’язку.

### EMB-001 · DDET-008 · Одночасне приєднання

Два телефони одночасно додають одну SATplug до різних домів. Коли пристрій блокує другий сеанс, як знімає блокування після обриву та як розрізнити зайнятий і вже приєднаний пристрій?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · Відповідь Embedded: ___

### EMB-002 · Home Data Model · Належність

Чи може пристрій одночасно належати кільком Home? Якщо дозволено лише один, як прошивка запобігає подвійному запису під час конкурентних операцій?

[Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721) · Відповідь Embedded: ___

### EMB-003 · Device Details · Перенесення

Два власники випадково розділили пристрої між A і B. Як безпечно перенести пристрій між домами та чи передбачено об’єднання домів? Для MVP переносить Owner обох домів, назва зберігається, після успіху відкриваємо цільовий дім. Яке підтвердження означає успіх для обох реєстрів?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · Відповідь Embedded: ___

### EMB-004 · DDET-008 · Перший доступ

Власниця відкрила вікно приєднання, а сусід першим надіслав BLE-запит. Як пристрій підтверджує вибір саме її телефона, зокрема на моделях без кнопки чи дисплея?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · Відповідь Embedded: ___

### EMB-005 · DDET-008 · Перший Coordinator

У MVP перший пристрій автоматично стає Coordinator. Як він підтверджує збереження HomeUID, членства та ролі? Як після обриву перевірити результат без створення другого Home?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · Відповідь Embedded: ___

### EMB-006 · ADD · Можливості пристрою

Для MVP очікуємо підтримку Coordinator усіма стартовими моделями. Як у майбутньому визначати здатність виконувати цю роль до призначення? Прапорець Coordinator показує поточну роль.

[ADD — Add Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847) · Відповідь Embedded: ___

### EMB-007 · HOME · Втрата Coordinator

У MVP показуємо лише діагностичне повідомлення. За якою ознакою та через який час визначати недоступність і відновлення зв’язку? Як згодом перепризначити роль без зміни HomeUID і появи двох Coordinator?

[HOME — Home Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818) · Відповідь Embedded: ___

### EMB-008 · ADD · Видимість HomeUID

Чи доступний повний HomeUID через GetInfo до автентифікації? Які дані про належність можна показувати сторонньому користувачу, враховуючи можливі збіги Home Hint?

[ADD — Add Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847) · Відповідь Embedded: ___

### EMB-009 · Home Data Model · Реєстр пристроїв

Пропонуємо вважати Coordinator джерелом актуального складу Home. Чи підтверджує це Embedded? Як розв’язати розбіжність між реєстром і членством, яке зберіг сам пристрій?

[Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721) · Відповідь Embedded: ___

### EMB-010 · Синхронізація · Другий телефон

Олена переносить пристрій з A до B, поки Олександр офлайн і має права лише в A. Як його застосунок отримає підтвердження видалення з A без розкриття B? Як виявляти додавання та видалення без хмари чи доступного Coordinator і відрізняти їх від відмови в доступі?

[Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060) · Відповідь Embedded: ___

### EMB-011 · Перенесення Coordinator

У MVP перенесення чинного Coordinator заборонено. Чи дозволити його перенесення після перепризначення ролі та як підтвердити, що попередній дім має нового Coordinator?

[HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113) · Відповідь Embedded: ___

### EMB-012 · Перенесення єдиного пристрою

У MVP перенесення єдиного пристрою заборонено. Чи дозволити це згодом і що тоді має відбутися з вихідним домом?

[HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113) · Відповідь Embedded: ___

### EMB-013 · Device Details · Новий Home з пристрою

Як підтвердити, що пристрій вийшов із A і став Coordinator нового B? Як відновити операцію, якщо зв’язок зник між цими кроками?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · Відповідь Embedded: ___

### EMB-014 · Device Details · Видалення пристрою

Хто може ініціювати Membership Reset окремого пристрою, яке підтвердження потрібне і які налаштування зберігаються? Чи видалення останнього пристрою має виконуватись лише через Delete Home?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · Відповідь Embedded: ___

### EMB-015 · HMAN-004 · Видалення з недоступними пристроями

У Home A п’ять пристроїв. Розетку вимкнено з мережі, тому вона не отримує команду скидання. Решта чотири пристрої підтверджують скидання. Робочий варіант Б для MVP: скинути членство доступних пристроїв, Coordinator — останнім, після підтверджень прибрати Home із застосунку. Вимкнений пристрій зберігає старий HomeUID до фізичного Membership Reset. Чи допустимо це? Як попередити власника про залишковий доступ і виконати скидання після ввімкнення?

[HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113) · Відповідь Embedded: ___

### EMB-016 · HMAN-004 · Недоступний Coordinator

Якщо Coordinator недоступний, як підтвердити повний склад Home і повноваження Owner? Чи блокувати видалення, зокрема коли недоступні всі пристрої?

[HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113) · Відповідь Embedded: ___

### EMB-017 · HMAN-004 · Часткове видалення

Після частини підтверджених скидань зв’язок обірвався. Як перевірити результат для кожного пристрою, безпечно повторити незавершені кроки та повідомити інших власників, щоб застарілий кеш не відновив видалений Home?

[Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060) · Відповідь Embedded: ___

### EMB-018 · Паспорти · Права учасників

Як передати запрошення й перевірити отримувача без хмари? Які повноваження паспорта потрібні для додавання, перенесення та скидання пристрою і як перевірити їх актуальність офлайн?

[Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721) · Відповідь Embedded: ___

### EMB-019 · Документи одного користувача на двох смартфонах

Один користувач має однакові документи на обох смартфонах. Як безпечно передати на другий смартфон паспорти та ланцюжки довіри й синхронізувати їх оновлення та відкликання? Як підтвердити право користування паспортом на другому смартфоні, якщо особистий закритий ключ першого не можна експортувати?

[Security & Trust Architecture · § 14.1](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626) · Відповідь Mobile / Embedded: ___

003 004
