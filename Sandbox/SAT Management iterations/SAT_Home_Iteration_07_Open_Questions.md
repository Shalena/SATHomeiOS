# SAT Home · Відкриті питання

**Ітерація 7 · 13 грудня 2026 року**

Джерело — [Mobile App — Functional Specification](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/491521) та 15 опублікованих дочірніх сторінок. Зведено тематично споріднені пункти. Під кожним записом наведено посилання на відповідні сторінки.

У реєстрі **20 питань EMB, 29 інших тематичних пунктів і 4 групи перевірок**. У другій частині нумерація діє лише в цьому файлі. Пункти EMB-002 та EMB-004 походять з основного тексту специфікацій. Для них сформульовано залишкову технічну перевірку. Погоджені правила MVP залишаються чинними.

Для першого обговорення з Embedded варто взяти EMB-005, EMB-009 та EMB-015–017. Вони впливають на перевірку створення дому, склад реєстру та безпечне завершення видалення.

## Питання з ідентифікаторами Confluence

### EMB-001 · Одночасне приєднання

Коли блокувати другий сеанс, якщо два телефони додають один пристрій до різних домів? Як звільнити блокування після обриву й відрізнити зайнятий пристрій від уже приєднаного?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889)

### EMB-002 · Належність одному дому

У MVP пристрій належить щонайбільше одному дому. Як прошивка забезпечить це обмеження за конкурентного запису HomeUID?

[Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721)

### EMB-003 · Перенесення між домами

Чи можна атомарно замінити HomeUID, відкритий корінь і паспорт без проміжного вільного стану? Як після обриву визначити, який комплект даних збережено, і звірити обидва реєстри?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136)

### EMB-004 · Перший доступ

Як фізично підтвердити вибір телефона, якщо два власники мають чинні паспорти різних домів? Як це працюватиме без кнопки чи дисплея? Самого першого BLE-запиту недостатньо.

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889)

### EMB-005 · Перший координатор

Яка відповідь прошивки підтверджує збереження HomeUID та isCoordinator після перезапуску? Як через захищений сеанс звірити обидва поля того самого пристрою з початковим наміром без дублювання дому?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · [Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136)

### EMB-006 · Можливості пристрою

Які відповіді засвідчують сумісність протоколу, підтримку приєднання, Ping і здатність бути координатором до призначення ролі, зокрема для невідомої моделі? Чи всі стартові моделі підтримують цю роль?

[ADD — Add Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847) · [UNK — Unknown Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/7536667)

### EMB-007 · Втрата координатора

За якими ознаками й тайм-аутами виявляти втрату та відновлення зв’язку? Як згодом замінити координатора без зміни HomeUID та появи двох координаторів?

[HOME — Home Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818) · [Connection Manager](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8257682) · [Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060)

### EMB-008 · Видимість HomeUID

Чи повертає GetInfo повний HomeUID до автентифікації? Що можна показувати сторонньому користувачу за можливих збігів Home Hint?

[ADD — Add Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847)

### EMB-009 · Склад дому

Чи веде координатор актуальний реєстр складу дому? Як узгодити його з підтвердженою фізичною належністю пристрою? Для окремого пристрою пріоритет уже має його автентифікований стан.

[Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136)

### EMB-010 · Оновлення другого телефона

Як повідомити офлайн-учасника дому A про перенесення пристрою, не розкриваючи дім B? Як без хмари чи координатора відрізнити зміну складу від відмови в доступі?

[Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060)

### EMB-011 · Перенесення координатора

У MVP заборонено. Чи дозволяти після перепризначення ролі та як підтверджувати заміну?

[HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113)

### EMB-012 · Перенесення єдиного пристрою

У MVP заборонено. Якщо згодом дозволити, що відбувається з вихідним домом?

[HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113)

### EMB-013 · Новий дім із наявного пристрою

Як перевірити вихід із A та призначення координатором нового B? Як відновити операцію після обриву між кроками?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · [Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721)

### EMB-014 · Скидання належності

Хто може ініціювати Membership Reset, яке підтвердження потрібне та які налаштування зберігаються? Чи вимагає останній пристрій процедури видалення всього дому?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136)

### EMB-015 · Недоступні пристрої під час видалення

Чи допустимо скинути доступні пристрої, координатора останнім, та прибрати дім локально? Як попередити про залишковий доступ і завершити скидання після ввімкнення решти пристроїв?

[HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113) · [Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721)

### EMB-016 · Перевірка перед видаленням

Як перевірити повноту складу й права Owner без координатора, включно зі змінами з інших телефонів? Чи блокувати операцію, коли всі пристрої недоступні?

[HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113) · [Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721)

### EMB-017 · Часткове видалення

Як звірити результат на кожному пристрої після обриву, повторити лише незавершені кроки й повідомити інших власників, щоб старий кеш не відновив дім?

[Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060) · [HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113)

### EMB-018 · Видача паспортів і обмін

Як перевірити отримувача й захистити запрошення від підміни? Як передати відкритий ключ і повернути підписаний паспорт із ланцюжком через QR, файл або хмару, включно з повним офлайн-сценарієм? Які права потрібні для додавання, перенесення й скидання та як перевіряти їх офлайн?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626) · [Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721)

### EMB-019 · Документи на двох смартфонах

Як передати й синхронізувати паспорти, ланцюжки та відкликання? Як довести володіння ключем на другому телефоні, якщо перший ключ неекспортований? Звірити сценарій спільного паспорта з рекомендацією § 14.1 про незалежні ключі та паспорти.

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626) · [Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060)

### EMB-020 · Повнота залежних ланцюжків

Як перед плановим перевипуском підтвердити повноту й актуальність переліку залежних паспортів, якщо їх могли видавати офлайн без координатора? Яке джерело або підтвердження дає таку гарантію?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626)

## Безпека й відновлення

### 1. Останній власник

Як за неповної синхронізації підтвердити наявність іншого чинного Owner перед добровільним виходом?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626) · [HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113)

### 2. Перший контакт

Як встановити захищений канал із виробом без екрана чи кнопок і перевіряти заводський сертифікат без інтернету? Вибір телефона описано в EMB-004.

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626) · [BLE Discovery](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4554753) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889)

### 3. Криптографічна специфікація

Які формати паспортів і ланцюжків, алгоритми, довжини ключів, підписи та бібліотеки підтримають цільові платформи?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626)

### 4. Матриця повноважень

Як визначити дозволи за роллю, дією та Scope, глибину делегування й блокування скомпрометованого ключа? Як перевидавати паспорти виробів після відкликання Owner? Для майбутніх груп визначити ідентифікацію та оновлення складу.

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626) · [Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060)

### 5. Час

Як перевіряти надійність часу, захищатися від переведення годинника назад і перевіряти строки під час активного сеансу?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626)

### 6. Підписане відкликання

Який формат запису, як доставляти докази прав, підтверджувати отримання та впорядковувати конкурентні адміністративні зміни?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626)

### 7. Заміна кореня

Як виконувати підготовку, фіксацію, захист від відкату, розв’язання конфліктів і перевипуск паспортів виробів? Як обліковувати часткову міграцію?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626)

### 8. Заводська ідентичність

Як захищати заводський ключ, виконувати сервісну заміну та розділити виробниче й тестове середовища DEV?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626)

### 9. Резервна копія

Які ключі переносні, який зашифрований формат контейнера, як отримати копію без старого сеансу та підтвердити доступ із нового телефона?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626) · [Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060)

### 10. Передача власності

Які мережеві секрети, персональні дані, історію та хмарні записи очищати або переносити? Як відновлювати кілька пристроїв фізично після втрати всіх ключів?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626)

## Обладнання та зв’язок

### 11. Відповідь координатора

Чи можна одним запитом щосекунди отримувати доступність і підтверджені фізичні параметри всіх пристроїв? Який формат, строк актуальності, межі затримки й критерії недоступності?

[Connection Manager](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8257682) · [Device State Manager](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8061051) · [HOME — Home Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818)

### 12. Маршрут

Як отримувати впорядковані сегменти з UID обох кінців, розпізнавати розрив і перемикати транспорт?

[Connection Manager](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8257682) · [Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060)

### 13. Ознака дому

Як обчислювати Home Hint без спільного секрету й забезпечити приватність при зміні кореня?

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626) · [BLE Discovery](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4554753)

### 14. Контракт BLE і GATT

Які UUID характеристик, поля Info, правила Write/Notify, кадрування, MTU та підтримувані версії протоколу? Як узгодити автентифікацію, фізичне вікно, кодування та зберігання HomeUID, передавання ключів і налаштування Wi-Fi?

[BLE Discovery](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4554753) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889)

### 15. Ідентифікація через Ping

Який сигнал дає пристрій, як довго, з яким повтором, дозволами до приєднання, форматом запиту й відповіді та тайм-аутом?

[DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · [UNK — Unknown Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/7536667)

### 16. Виявлення та кеш

Як відновлювати актуальне посилання платформи за deviceUID, обробляти конфлікт ідентичності й визначати строк актуальності результатів? Коли оновлення кешу потребує автентифікації?

[BLE Discovery](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4554753) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · [HOME — Home Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136)

## Модель дому, зберігання та хмара

### 17. Вибір дому

Уточнити резервний порядок вибору дому, склад HomeSummary і сортування домів та пристроїв. Правило переходу до нового дому вже задане NAV-012.

[Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721) · [HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113)

### 18. Назви

Затвердити межі довжини, підрахунок символів, нормалізацію, унікальний ключ і повернення до стандартної назви за чинним порядком вибору.

[Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721) · [HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889)

### 19. Відновлення операцій

Як показувати підтверджену розбіжність після перезапуску? Як не повертати примусово видалену локальну картку під час наступної синхронізації?

[Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136)

### 20. Хмарна реєстрація

Як реалізувати первинну реєстрацію виробом, зіставлення HomeUID із serverHomeID, докази належності й переходів, перевірку віддалених команд на пристрої?

[Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060) · [Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626) · [Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721)

### 21. Обліковий запис

Як розділити локальні й спільні доми, права та незавершені операції при виході, зміні акаунта або телефона? Як зіставляти записи без злиття за назвою?

[Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060) · [Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721) · [HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113)

### 22. Версії та міграції

Які правила версій, курсорів, знімків, змін, зберігання ключів ідемпотентності й позначок видалення? Як мігрувати старі локальні записи та відновлювати дані без відкату прав?

[Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136) · [HOME — Home Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818)

### 23. Спільні метадані після MVP

Чи потрібні спільні назви? Як визначати власника метаданих, пріоритет джерел та унікальність назв для кількох акаунтів?

[Home Data Model](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5406721) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136) · [Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060)

### 24. Серверний контракт

Узгодити технології, API, структури повідомлень, політики приватності, захисту й резервування серверних даних.

[Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060)

## Каталог та інтерфейс

### 25. Каталог продуктів

Хто відповідає за коди першого релізу, назви й зображення? Як версіонувати каталог та обирати переклад, якщо локалізація відсутня?

[Product Catalog](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/7831583) · [BLE Discovery](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4554753) · [ADD — Add Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847) · [Design System](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/196837)

### 26. Назва і зображення моделі

Затвердити загальний локалізований підпис, резервне зображення, поведінку без локальної назви та показ productName другим рядком.

[Product Catalog](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/7831583) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136) · [ADD — Add Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847) · [UNK — Unknown Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/7536667)

### 27. Неповні результати

Що показувати без Service Data наприкінці циклу, за невідомої версії або конфлікту ідентичності? Як маркувати неактивні, застарілі й помилкові дані та відображати діагностику?

[ADD — Add Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847) · [BLE Discovery](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4554753) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889)

### 28. Стани екранів

Уточнити запит дозволів і помилки BLE, завантаження, додаткові статуси, поведінку Info, доступність налаштувань пристрою та показ Product ID і серійного номера.

[ADD — Add Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · [HOME — Home Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818) · [Design System](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/196837)

### 29. Макети й тексти

Погодити кольори HEX, типографіку, адаптивні розміри, відступи, фінальні макети Figma, ключі локалізації, переклади й переходи між компонентами.

[Design System](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/196837) · [ADD — Add Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · [HOME — Home Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818) · [HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113)

## Перевірки до реалізації та випуску

### 30. Пакет і декодування

Перевірити порядок байтів, довжини, попередній 8-байтовий формат, невідому версію, нульовий серійний номер, усі комбінації прапорців належності та конфлікти ідентичності.

[BLE Discovery](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4554753) · [Модель даних пристрою](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4784136)

### 31. Сканування

На iOS, Android і в nRF Connect перевірити UUID-фільтр, Scan Response, повторні результати, однакові назви, зміну прапорців і одночасну роботу Wi-Fi. Перевірити приклади Swift і Kotlin на обладнанні SAT.

[BLE Discovery](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4554753) · [ADD — Add Device Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889)

### 32. Паралельні з’єднання

Перевірити мінімум два з’єднання та цільові три, ADV_IND ↔ ADV_SCAN_IND, визначення можливості підключення без нового прапорця, тайм-аути, події та Force Connect після звільнення слота.

[BLE Discovery](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4554753) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889)

### 33. Сумісність і доступність

Перевірити обмеження ресурсів, діагностику, тестові вектори, узгодженість платформ на обладнанні, інтерактивні переходи, доступність і контрастність.

[Security & Trust Architecture](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/8126626) · [Data Persistence & Cloud Synchronization](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/4653060) · [Design System](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/196837) · [HMAN — Home Management Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/5210113) · [DDET — Device Details Screen](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2981889) · [App Navigation](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/229527)

