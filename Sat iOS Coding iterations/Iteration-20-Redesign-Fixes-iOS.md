# Ітерація 20 — виправлення редизайну iOS

Дата: 2026-12-23. [Вхідне завдання](Artifacts/Iteration-20/Source-request.md). Реалізація локальна поверх незакоміченого I19; main відстає від origin/main на один коміт документації. Чужі зміни не скидались. Commit/push не виконані.

## Підсумковий стан

Виправлення I20 та додаткові зауваження користувачки внесені. Остання Debug-збірка успішно встановлена й запущена на Olena’s iPhone після виправлення прозорості SATBack. Тести не змінювалися й не запускалися. Повне візуальне приймання, свайп Back та hardware BLE не заявляються перевіреними. Commit/push не виконувалися.

Ключові завершальні правки:
- Обмежена ширина footer: фактична причина виходу молекули за екран — 1048 pt замість 402 pt. Runtime-геометрія після правки підтверджує правильні межі фону. Розміщення молекули розраховане за наданим референсом; остаточне візуальне підтвердження ще потрібне.
- Замість системного Back з білим колом використано спільну кастомну шапку й вектор SATBack з Figma 17:139 / 17:89. Із експорту видалено фоновий rect, який спричиняв чорний прямокутник. Оригінальний контур збережений, touch area 44×44 pt.
- У DDET під час connecting/preparing використовується SATLoader замість системного ProgressView.

## Зміни та стан приймання

| ID | Причина та реалізація | Файли / компоненти | Фактична перевірка / блокери |
| --- | --- | --- | --- |
| I20-001 | Молекулу обрізала 24 pt смуга; додатково intrinsic width footer розширював background до 1048 pt. Прибрано смугу, обмежено footer фактичною шириною GeometryReader. Оригінальний trace й alpha збережені; scale/rotation/offset перераховано за новим референсом | SATPresentation: SATScreenBackground, SATHeaderDecoration; HomeView, AddDeviceScreen | Компілюється. Остаточна композиція, відсутність перекриття status/Back/Settings і довгих назв на реальному екрані НЕ прийняті; потрібен ручний огляд |
| I20-002 | Dev Console раніше займала окремий рядок HOME. Тепер лише Settings, під #if DEBUG, той самий маршрут й accessibilityIdentifier | HomeView, SATSettingsScreen | Debug і Release компілюються; шлях повернення до Settings зберігає NavigationStack. Ручний перехід не виконувався |
| I20-003 | Старий SATSettings.png — 24×24 px; збільшувався до 32 pt після растрового маскування. Завантажено оригінальний SVG Figma, збережено vector data; прямий template rendering | SATSettingsVector.imageset, SATHomeHeader | Джерело та розміри підтверджені; SVG root 28.8×28.8, slot 32 pt, touch 44 pt. [Походження та hash](Artifacts/Iteration-20/Settings-vector-provenance.md) |
| I20-004 | Додано коротке SATRed підкреслення 28×2 pt під початком назви. SATHomeName має chevron у preview | SATPresentation, HomeView | SC-001 має один локальний дім, маршруту вибору немає. Production не показує фальшивий dropdown. Поведінка перемикання домів потребує рішення власниці |
| I20-005 | Квадратні сегменти замінені спільним контейнером з контуром 34 pt та широкими 52×30 pt візуальними сегментами; label touch height 44 pt. List — три лінії без крапок; Grid — контурні квадрати. Прибрана окрема тінь вибраного квадрата | SATLayoutControl | homeDeviceLayout, selected trait та адаптивне компонування збережені. Компілюється; persistence/AX в цій ітерації не запускались |
| I20-006 | У SATConnectionCard failed досі використовував SATRed.opacity(0.08) та червоний title. Тепер shared warning surface + WarningTitle/Body. Такий самий застарілий retryable network error у DEV Console також переведений на warning tokens | SATComponents, SATPresentation, DevConsoleScreen | Figma 17:80 підтверджує старий fixed pink/red. Light HOME warning 425:3292 і Dark 425:3331 підтверджують затверджені burgundy tokens. Окремого Dark connection-timeout frame у переглянутій структурі не знайдено; повна відповідність саме такого frame не заявляється |
| I20-007 | Системне оформлення Back лишало біле коло. Native navbar прихований, shared SATNavigationHeader використовує asset SATBack із Figma: контур 7×13, touch 44×44, dismiss(). Фон rect видалений з SVG; жестові delegates не змінені | SATNavigationTitle, SATNavigationHeader, SATBack.imageset | Остання Debug-збірка з SATBack успішно запущена на iPhone. Остаточний вигляд і swipe ще не підтверджені; NavigationStack збережений |
| I20-008 | DDET не задавав фон ScrollView, нижній inset мав Surface. Додано Background із safe area, inset теж Background; інформаційні картки залишилися Surface | DeviceDetailsScreen | Компілюється. Шов, scroll і safe areas потребують ручного огляду обох тем |
| I20-009 | Об'єднаний рядок розділено: Theme, Bluetooth, App Language, About, Debug Dev Console. Єдина колонка контурних векторних іконок і touch height 44 pt. Bluetooth — стандартний контурний glyph, інші — SF Symbols | SATSettingsScreen, Localizable.xcstrings | Theme/About зберігають маршрути; Bluetooth і Language обидва відкривають UIApplication.openSettingsURLString. Private URL schemes не додаються. Назви Settings, Theme, Bluetooth, Language, About мають uk/en/ru переклади; Dev Console — однакова технічна назва verbatim для всіх мов |

## Межі

Збережені BLE/TCP, timeout/retry, flags, ProductID, локальний дім, homeDeviceLayout та appearanceMode. Логотип, LaunchScreen та AppIcon не змінювалися. Критичні storage errors, системні alerts, destructive disconnect, validation і червоні primary CTA не перефарбовані. Широкий переклад інших екранів I19 не входив у I20.

Figma використана тільки для читання: HOME `425:3280`, shared Connection/Error `17:80`, Dark warning `425:3331`, metadata Screens `17:2`. Розбіжність connection error зафіксована; застосовано пріоритет явно погоджених вимог I20. Figma й Confluence не редагувались і не оголошуються синхронізованими.

## Перевірки

| Перевірка | Результат |
| --- | --- |
| Debug iPhone, app only | Успішно: [лог](Artifacts/Iteration-20/Build-logs/BuildProject-Log-20261223-145323.txt) |
| Release iPhone, app only до додаткових правок о 18:14–18:29 | Успішно: [лог](Artifacts/Iteration-20/Build-logs/BuildProject-Log-20261223-145331.txt) |
| Unit/UI/snapshot, build-for-testing | Не запускалися за прямою вказівкою користувачки |
| Зміни тестів | Відсутні в I20: [звірка хешів](Artifacts/Iteration-20/Test-sources-integrity.md). Попередні незакомічені зміни тестів I19 залишені |
| Фізичний запуск I20 | Остання Debug-збірка запущена на Olena’s iPhone; [лог](Artifacts/Iteration-20/Build-logs/RunProject-Log-20261223-182849.txt) |
| Preview / повне ручне приймання | Не виконувалось; є screenshots користувачки та runtime-діагностика. Остаточні Light/Dark/AX, molecule placement, Back/swipe та hardware BLE не підтверджені |
| git diff --check | Без помилок |

Успішна збірка не закриває візуальне приймання. Наступне: ручний огляд HOME List/Grid, ADD, DDET timeout, Settings і native Back у Light/Dark, з довгими назвами/AX та різною шириною. Автоматичних тестів не починати без нового дозволу; тести не змінювати. Після рішення щодо dropdown може знадобитися окреме продуктове завдання.

## Історія доповнень 2026-12-23

Нижче збережені проміжні спроби й спостереження; актуальна реалізація описана в підсумку вище.

### 18:14 — молекула

На наданому користувачкою screenshot молекула після першої правки I20 відсутня. Перероблено layout SATScreenBackground: явні розміри через GeometryReader, окремий верхній декоративний шар, позиція від ширини екрана замість від’ємного offset на overlay кольору. Safe-area extension застосовується окремо до основного фону та footer. Debug app збирається. Виконано запуск для перевірки виправлення; візуальне підтвердження від користувачки ще очікується. Тести не змінювалися й не запускалися.

18:15: screenshot показав неправильне розміщення зліва та шов перед CTA. GeometryReader/position прибрано; використано topTrailing overlay з окремим 200×200 контейнером для повернутого оригінального вектора. Фон HOME/ADD застосовується після safeAreaInset, щоб охоплювати нижні дії. Оновлена Debug-збірка успішно запущена на iPhone; результат ще потребує візуального підтвердження. Тести не запускалися.

18:19: користувачка надала цільовий референс. Положення перераховано за двома опорними точками оригінального trace; [розрахунок і припущення](Artifacts/Iteration-20/Molecule-placement.md). Параметри 180.03×176.49, −14.5667°, trailing 25.8, top −104.77; mirror/rotation мають спільний pivot. Це замінює попередні орієнтовні координати. Debug-збірка успішно запущена на iPhone; візуальне приймання ще не підтверджене.

18:21: причину невидимості підтверджено runtime-геометрією: footer scaledToFill нав’язував background ширину 1048.245 pt, global x=−323.123 на екрані 402 pt; layout молекули починався x=545.093 поза екраном. Footer обмежено geometry.size.width усередині GeometryReader; після виправлення background global=(0,0,402,874), molecule layout=(221.97,0,180.03,176.49), до render offset. Тимчасові діагностичні print прибрані. Це підтверджує усунення layout overflow, але не замінює візуальне приймання.

Додаткове зауваження DDET: системний ProgressView у shared SATConnectionCard замінено на чинний SATLoader під час connecting/preparing. Тексти, стани та BLE-логіка незмінні; успадковані Reduce Motion і lifecycle SATLoader. App-only збірка успішна; тести не змінювалися й не запускалися. Підключення з фізичним пристроєм не перевірялося.

18:24: користувачка підтвердила, що native Back лишився з білим колом. Попередню UIKit-настройку SATNativeBackAppearance видалено. SATNavigationTitle тепер приховує системний navbar та додає shared SATNavigationHeader через top safe-area inset: custom plain chevron.left, 44×44, accessibility label «Назад», без кола/тіні/рамки, dismiss() поточного маршруту. NavigationStack і його gesture delegates не замінювалися; фактичний swipe ще не перевірений. Debug-збірка успішно запущена на iPhone, разом із попередньою заміною DDET loader. Тести незмінні, не запускалися.

18:27: Back звірено з наданим Figma 17:139. Header 62 pt, центр кнопки x=36 pt, navigation title має inset 66 pt. На прохання користувачки імпортовано окремий оригінальний SVG SATBack із source 17:89, artwork 7×13 у hit area 44×44; [походження](Artifacts/Iteration-20/Back-vector-provenance.md). Це замінює SF Symbol та проміжний текстовий glyph. Figma не редагувалась; тести незмінні.

18:29: виправлено чорний прямокутник SATBack — Figma export включав opaque background rect. Прибрано тільки rect, оригінальний path та розмір збережені; runtime asset тепер прозорий. Успішно зібрано й запущено на iPhone, тести не запускалися.
