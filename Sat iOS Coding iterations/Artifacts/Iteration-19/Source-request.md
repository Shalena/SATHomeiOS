# SAT Home · Ітерація 19 · Redesign для iOS — завдання Xcode Codex

**Підготовлено:** 23.12.2026 · SAT Management.  
**Ціль:** перенести затверджений дизайн I19 у чинний SwiftUI-застосунок SATHomeiOS, зберігши його функціональність. Не імплементувати непідтверджені бізнес-сценарії лише тому, що вони показані у Figma. Не змінювати Figma, Confluence, Android, сайт або HTML-стенд.

## 0. Джерела, пакет і межі

- [Design System v20](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/196837/Design+System), [Color Book v2](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/17235971/Color+Book), [Typography Book v3](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/17694728/Typography+Book), [Style Book v1](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/18481153/Style+Book). I19 **замінює** типографіку I17.
- [HOME v58](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850818/HOME+Home+Screen), [ADD v23](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/2850847/ADD+Add+Device+Screen), [App Navigation v49](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/229527/App+Navigation), [Product Catalog](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/7831583/Product+Catalog). Версії — на момент затвердження I19; перевір актуальні погоджені вимоги, якщо є доступ.
- Figma [After Redesign](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?version-id=2435913216717800641), [12 пар Light/Dark](https://www.figma.com/design/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=425-3274), [основний прототип](https://www.figma.com/proto/uUN3xkTWjeQeodLV5E2LqE/SAT-Systems?node-id=43-609&page-id=43%3A608). Figma-версія має відомі візуальні відхилення; не копіювати їх у реалізацію.
- Візуальний еталон [HOME](https://sat-home-i19-prototype.greatredwood6.chatgpt.site/#home) і [ADD](https://sat-home-i19-prototype.greatredwood6.chatgpt.site/#search). Локально `reference/prototype.html` — самодостатній HTML для перегляду, не переносити його у WebView чи production UI.
- [Знімок I19](https://github.com/Shalena/SATHomeiOS/blob/main/Sandbox/SAT%20Management%20iterations/SAT_Home_Iteration_19_Snapshot.md). [Пакет Figma I19](https://chatgpt.com/library?file_id=libfile_dc7e2560df688191832ba64d2a4a78ad&account_id=personal), [звіт Figma](https://chatgpt.com/library?file_id=libfile_5fe7aaab750881918a95e8f8dadcfbfc&account_id=personal). Повна специфікація Figma скопійована в `reference/approved_Figma_spec.md`; конфлікти вирішувати за затвердженими вимогами, не за згенерованим PNG.
- `reference/Figma_Corrections_pending.md` — відкритий коригувальний пакет, **не застосований до Figma**; не є дозволом змінювати Figma або додавати нову функціональність. У нативному UI від початку дотримуйся вже погоджених вимог: не обрізати плашки й кнопки, не малювати фірмовий елемент поверх UI, правильний системний статус-бар, розміри фото й контурний Grid, бірюзовий статус готовності. Q01 «Приєднатися» не вирішувати самостійно.

**Ресурси:** розпакуй `SAT_Home_I19_Xcode_Package.zip` поруч із MD. Саме ця папка містить `assets`, `reference`, `SHA256SUMS.txt`. Якщо передано лише MD, локальний шлях до повної папки на машині власниці: `~/Documents/ChatGPT/SAT Management/SAT_Home_I19_Xcode_Package/`. Не використовуй сторонню `assets` із Downloads. Перевір повноту та SHA256; якщо ресурсів бракує, не генеруй нові та не підміняй їх, повідом конкретно яких немає.

### Перед будь-якими змінами

1. Читай `AGENTS.md`, `Sandbox/README.md`, останній знімок розробки, `Sandbox/SC-001-first-device-ble.md`, `Sandbox/SC-002-dev-console.md` якщо стосується, `Sat iOS Coding iterations/README.md` і `Sat iOS Coding iterations/Iteration-18-Logo-iOS.md`. Не запускай автоматичні тести без окремого явного підтвердження користувачки (див. §10).
2. `git status --short --branch`, `git rev-parse --show-toplevel`, `git rev-parse HEAD`. Відомий базовий коміт брендингу I18 `5cbd6599fab577ac3afbd687bb2ceeb933819001` у main. На момент останнього читання локальна копія чиста, може відставати від origin/main через коміт документації I19. Не робити checkout/reset/stash/force-push, не перезаписувати чужі зміни. За потреби погодити синхронізацію.
3. I18 не повторювати: SATBrandLogo 40 pt на HOME, нативний LaunchScreen 120 pt та затверджений AppIcon 1024×1024 уже є. SVG SHA256 `054b92968592dc4dcfd0a6501083396b1868de471408cf0d5adfb0dbd6f1b778`. Не перефарбовувати/замінювати знак. Не міняти LaunchScreen або AppIcon заради I19. Фізичний запуск I18 не підтверджено, попередні тести описані в його звіті.

## 1. Поточний iOS-контекст (читання коду, HEAD 5cbd659)

| Місце | Фактичний стан / напрям змін |
|---|---|
| `Views/SATComponents.swift` | SATStyle опирається на 7 статичних Color Sets; SATTypography має 10 ролей I17, Nunito Sans wght 700 та Montserrat 400/600; SATFontModifier уже використовує ScaledMetric. SATCard, primary/secondary button styles, SATProductPlaceholder, SATInfoButton, SATNavigationTitle. Мігрувати на єдині семантичні кольори, 16 ролей і компоненти; не створювати паралельну систему. |
| `Views/RootView.swift` | NavigationStack + `.preferredColorScheme(.light)`; Route у `Classes/Coordinator.swift`. Прибрати примусову світлу тему, застосувати єдиний вибір теми на корені; додати мінімальні presentation routes для Settings/Theme/About (або еквівалентну наявну схему). |
| `Views/HomeView.swift` | Шапка з логотипом, Debug Dev Console, Settings confirmationDialog та Info; home name нижче, `@AppStorage("homeDeviceLayout")` з Picker, червоний tint, placeholder, ScrollView і safeAreaInset. Мігрувати на новий вигляд, зберегти ключ layout і чинні дії/маршрути. |
| `Views/AddDeviceScreen.swift` | Native ProgressView при `isScanning`, DiscoveredSATRow з placeholder, статусами й S/N, CTA, існуюче disabled правило, `.task`/`.onDisappear`. Замінити лише presentation, не чіпати scan pipeline. |
| `Views/DeviceDetailsScreen.swift`, `DataExchangeScreen.swift`, `Services.swift`, `DevConsoleScreen.swift` | Міграція спільних токенів/шрифтів/компонентів та видалення лише глобальної Info, якщо є. Не переробляти UX або протокол. Debug Dev Console зберегти. |
| `Classes/Coordinator.swift`, `Helpers/DiscoveredDevice.swift`, `Classes/BlueManager.swift` | Home зараз одна локальна SC-001 структура; SavedSATDevice має serialNumber, productID, peripheralID; немає production каталогу/метрик/реальних trust-паспортів, резервування та повного HOME Management. Не вигадувати ці дані/функції; без змін BLE, TCP, flags, trust, persistence дому. |
| `Resources/Typography/`, `Info.plist`, `Assets.xcassets` | Уже вбудовані variable Nunito Sans та Montserrat з OFL; UIAppFonts — дві гарнітури. Є залишки файлів Inter у Resources, перевір target membership і залежності. |

**Відома функціональна розбіжність:** у BlueManager поточний scan timeout 12 с, у специфікації ADD заявлено до 10 с. Це редизайн, не зміна BLE-логіки. Не змінювати таймер без окремого погодження; зафіксувати розбіжність. Не прив'язувати анімацію до штучного таймера.

## 2. Design System — Color Book

Додай три нові брендовані Color Sets, збережи наявні імена/HEX. Canonical sRGB тільки в Assets; не розкидати HEX по View. Базові кольори є константами, **не** міняти SATWhite/SATBlack залежно від теми. Додай semantic colors Any/Dark (або єдиний строго типізований resolver з однаковим результатом). Відокремити Background від Surface; застарілі `SATStyle.surface/card/control` перевіряти по семантиці використання, не сліпим search/replace. Fixed white CTA text незалежно від теми. Не використовувати red як загальний selection tint.

| Бренд | sRGB | Призначення |
|---|---|---|
| SATRed | #E3000F | Основні CTA, критичні помилки |
| SATBlack | #000000 | Фіксований базовий колір |
| SATWhite | #FFFFFF | Фіксований білий |
| SATGraphite | #454E52 | Другорядний текст Light |
| SATTeal | #12879F | Операції, loader, pulse |
| SATBurgundy (новий) | #4F0B0B | Warning, брендований декор, футер |
| SATGray | #C7CBCD | Рамки/розділювачі |
| SATLightGray | #F0F2F3 | Світлий фон |
| DarkBackground (новий) | #222629 | Темний фон, не чорний |
| DarkSurface (новий) | #303538 | Темна картка |

| Семантична роль | Light | Dark |
|---|---|---|
| Background | #F0F2F3 | #222629 |
| Surface | #FFFFFF | #303538 |
| PrimaryText | #1F2427 | #F6F7F7 |
| SecondaryText | #454E52 | #C3C9CC |
| Divider | #C7CBCD | #626B70 |
| SegmentedBackground | #DDE0E2 | #3B4043 |
| SegmentedSelected | #FFFFFF | #575F64 |
| WarningSurface | #F1E6E6 | #382322 |
| WarningTitle | #4F0B0B | #F8E9E8 |
| WarningBody | #4D3A3A | #E5CECB |
| WarningDivider | #AF7A7A | #986465 |
| WarningButton | #4F0B0B | #4F0B0B, stroke #9B6461 |
| UnavailableStatus | #677177 | #ADB5BA |
| DisabledControl | #E6E9EB | #424A4E |
| OperationalAccent | #12879F | #12879F |
| ActiveStatus — ADD / HOME | ADD #086D82; HOME за затвердженими ролями | #72CCD8 або #75CDD8 відповідно до еталона |
| BrandMoleculeHeader | #4F0B0B, alpha 13% | #B58A86, alpha 19% |

SATRed CTA з білим текстом. Disabled — фон DisabledControl, текст контрастний SecondaryText. Warning button — білий текст в обох темах. Не дублювати alpha на Color і View одночасно. Нейтральний List/Grid, без бурштинового, нового green або синього info. Зберегти red для критичних станів, семантику операцій, системних permission alerts та функціональних іконок.

## 3. Theme Settings і глобальна інформація

- Єдине типізоване налаштування (`system/light/dark`, пропоноване ім'я ключа `appearanceMode`, узгодити з чинним persistence). `@AppStorage` лише для preference; default/невідоме значення → system. На корені `.preferredColorScheme(nil/.light/.dark)` відповідно до вибору. Не копіювати UI на дві незалежні гілки; усі екрани та sheets отримують тему, system автоматично реагує на ОС. НЕ глобально змінювати OS settings. Перевір після relaunch і зміни системної теми.
- Settings — доступна шестерня ~32 pt, зона натискання ≥44×44; існуюча дія переходу до Bluetooth і мови в системних налаштуваннях лишається доступною. Ввести пункт «Тема оформлення» з варіантами «Системна», «Світла», «Темна» і позначенням вибраного. Не створювати в коді нові REST/backup/language flows, якщо їх немає; не втрачати існуючі. Повернення Back зберігає стек і стан HOME.
- «Про застосунок»: SAT Home, фактична версія `CFBundleShortVersionString`, номер збірки `CFBundleVersion`, виробник/підтримка лише з підтвердженого джерела; якщо відсутні — «—», не придумувати. Перенести чинний зміст загальної Info (alert) у About, якщо передбачений. Видалити глобальний `SATInfoButton` (HOME, ADD, усі інші фактичні виклики); прибрати тільки застарілу UI-дію та переходи. НЕ прибирати інформацію про пристрій, операційну діагностику або warning.
- Статус-бар і home indicator — нативні iOS. Не малювати 9:41, 100%, Wi-Fi, fake battery у SwiftUI. Перевір читабельність при обох темах; декоративний фон не має перекривати системні affordances.

## 4. Typography Book — повна заміна I17

Переважно онови існуючий `SATTypography` та `satFont`, збережи Dynamic Type/scaled metric і variable font axes. Для заголовків реальний `wght=800`, не synthetic bold; Montserrat 400/500/600 відповідно до ролі. Верифікуй, що UIFontDescriptor/CoreText зчитують потрібні variation axes; не завантажуй нові платні шрифти. PostScript name у поточних файлах не дорівнює назві потрібної ваги; користуйся перевіреним механізмом дескриптора з wght. Усі розміри нижче — стандартні pt, масштабування тексту зберегти. Не обмежувати користувацький Dynamic Type для підгонки пікселів.

| Стиль SAT | Гарнітура | Вага | pt |
|---|---|---:|---:|
| homeTitle | Nunito Sans | 800 | 22 |
| screenTitle | Nunito Sans | 800 | 22 |
| navigation | Nunito Sans | 800 | 20 |
| section | Nunito Sans | 800 | 18 |
| device | Nunito Sans | 800 | 16 |
| alertTitle | Nunito Sans | 800 | 15 |
| deviceGrid | Nunito Sans | 800 | 14 |
| metric | Montserrat | 400 | 25 |
| metricGrid | Montserrat | 400 | 21 |
| unit | Montserrat | 400 | 19 |
| button | Montserrat | 600 | 16 |
| body | Montserrat | 400 | 14 |
| secondary | Montserrat | 400 | 11.5 |
| smallButton | Montserrat | 600 | 11.5 |
| caption | Montserrat | 500 | 10.5 |
| status | Montserrat | 600 | 11 |

Line-height орієнтир: заголовки 1.15–1.22; Metric/Unit/Button 1.2; Body 1.5; Secondary 1.45; Caption/Status 1.4; компактний warning description 1.35. Враховувати фактичну font metrics SwiftUI, не додавати сліпо absolute line spacing як CSS line-height. Метрика й одиниця — різні стилі, локалізоване число. Не змінювати системний status/permission UI та технічний monospace. Мігруй усі активні View, mixed ranges без втрати семантики; старі тести I17 онови лише для затверджених нових значень (не вимикай регресійні перевірки).

**Inter:** аудит фактичних використань та ресурсів, не пошук підрядка `Inter` у `Interface`. За HEAD I18 у Info.plist уже лише дві variable гарнітури; старі `Resources/InterVariable.ttf`, `Inter-LICENSE.txt` є в дереві. Перевір target membership, build settings, references, previews, тести; видали невикористаний Inter із app bundle/project та застарілі незадіяні font resources, не чіпай архівні звіти/ліцензії історичних артефактів. У звіті залишки й причини. Не змінювати системні шрифти.

## 5. Style Book — спільні ефекти та геометрія

Створи reusable styles/modifiers замість копій по View. CSS/Figma blur відрізняється від SwiftUI shadow radius; таблиця — погоджений референс, візуально наближай нативним способом і документуй технічне зіставлення без довільних нових кольорів. Тіні карток **без офсету**, два шари. Не використовувати масивну рамку замість широкої тіні.

| Effect | X / Y / blur / spread | Light | Dark |
|---|---|---|---|
| CardShadow primary | 0/0/23 L, 24 D/1 | #20292D 13.7% | #000000 34.5% |
| CardShadow secondary | 0/0/8 L, 9 D/0 | #20292D 3.9% | #000000 13.3% |
| DeviceShadow | 0/5/5/0 | #161C23 22% | #000000 50% |
| DeviceContactShadow | розмита еліптична форма, blur 3 | #293036 22% | #000000 40.8% |
| ControlShadow | 0/2/5/0 | #000000 7.5% | #000000 18.8% |

Radius: Card/Warning 17, PrimaryButton 12, SegmentedControl 9, сегмент 7, CompactWarningButton 7, DiscoveryIconContainer 13. Spacing: горизонтальні 12, List gap 14, Grid gap 10, divider 1, content gap 10. Не зменшувати touch targets <44 pt, не фіксувати висоту картки, що обрізає тексти при AX. У стандартному розмірі HOME List minHeight ≈113 pt, фото-контейнер висотою ≈100, фото contain ≈88×90; Grid minHeight ≈153. ADD row minHeight ≈110, Bluetooth контейнер 50×50. Для вузьких/AX: ViewThatFits / адаптивна колона, висота за контентом. ScrollView та safeAreaInset не закривають останні рядки або CTA; тіні можуть виходити за bounds картки.

### Фірмова молекула вгорі та футер

- Джерело: `assets/brand-molecule-traced.svg` — погоджений Codex trace 7 контурів exact alpha-маски 712×698, не переробляти. `assets/brand_molecule_mask_reference.webp` — оригінальна alpha-маска еталона. Вектор імпортувати або коректно конвертувати у PDF/asset, Preserve Vector Data де підтримується; зберегти форму/дірки. Відтінок/alpha з семантичного Header один раз. Декор `accessibilityHidden(true)`, `allowsHitTesting(false)`. Стандартний фрагмент ≈146×143.1, top −88/right 51, vertically mirrored, rotate −58°, pivot 55.2%/54.4%; це параметри HTML, перевір реальну native safe area. Вибрати позицію, що не перетинає status bar, Settings, indicator, Back або назву дому; залишити видимими характерні нерівності. Тільки HOME/ADD і раніше погоджені місця; не додавати повсюди.
- Футер HOME/ADD: `assets/footer_texture_reference.webp`, плавна прозора маска на приблизно 196 pt. Згори opacity 0 → 2.5% @13% → 9.5% @26% → 22.5% @40% → 43% @55% → 67% @69% → 88% @85% → 100% внизу. SATBurgundy під текстурою з тією самою маскою; не залишати різкого бордового зрізу. Декор позаду CTA, нижня safe area; CTA SATRed / white. Урахувати keyboard/iPad/landscape і не перекривати контент. Імпортуй WebP у asset-compatible формат без зміни пропорцій, alpha/кольорів.

## 6. HOME UI — редизайн чинних станів

1. В шапці SATBrandLogo 40×40 (I18 original), вертикальна нейтральна лінія, поточне `home.name` поруч, Settings справа. Dropdown показуй лише якщо надана чинна навігація/функція вибору дому; не створюй фальшивий picker для одного дому. Якщо multi-home ще не реалізовано, використай існуючу назву без нефункціонального dropdown і зафіксуй. No Homes — не створювати демонстраційний «Мій дім». Зберегти recovery/search/storage error/Dev Console та чинні доступні дії. Не переносити «Приєднатися» без погодження Q01 й не додавати його як фейкову кнопку. Справжній загальний індикатор каналу лишити там, де він реалізований; не малювати фіктивний Wi-Fi стан.
2. «Збережені пристрої», сіра двосегментна List/Grid панель, контурні `list.bullet` / `square.grid.2x2` або точні векторні іконки. Використовуй існуючу `homeDeviceLayout` persistence. Не `.tint(SATStyle.accent)`; активний сегмент Surface/SegmentedSelected, фон SegmentedBackground. Accessibility labels і selected value; не color-only. Збережи поведінку 2 колонки / 1 на AX, ніяких змішаних режимів.
3. List: зображення/декор ліворуч, vertical divider 1, назва й метрика праворуч, navigation chevron. Grid: фото зверху, назва/метрика нижче без divider. Зберегти чинний tap → Details або search suggestion; з відомими станами недоступності картка залишається actionable згідно з HOME. В AX переносити, не стискати. Візуально align по центру області фото, не всього SVG чи картки. DeviceShadow + contact shadow; не template-mask фото. Прозорі PNG/WebP, aspect fit, без білих квадратів. Не показувати статичну молекулу під фото.
4. Product image resolution: `productID` з реального запису/затвердженого Product Catalog, customer name якщо модель підтримує; затверджені assets — §9. Поточний SC-001 не має повного каталогу, тестовий ProductID 0x0405 **не** є кодом термостата. Не виводити тип за назвою BLE, S/N, чергою чи випадковими даними. Створи чистий reusable presentation resolver / asset registry, який приймає **підтверджене** зіставлення; до його наявності — чинний fallback «Пристрій SAT». Можна використати всі три зображення у previews/ізольованих fixtures для візуальної перевірки; НЕ у production як довільні моделі. Не змінювати SavedSATDevice/persistence/dedup або протокол для картинки.
5. Метричний компонент: `metric`/`metricGrid` + `unit`, доступно окремі ranges. Лише реальні актуальні дані; при відомій моделі й відсутньому значенні — «—» та підтверджена одиниця згідно HOME. Якщо метрики взагалі не передаються / модель невідома, не додавати 22,5 °C, 65 °C, кВт або фальшивий статус. Не вважати `savedPeripheral(...) != nil` доказом доступності: це retrieval/cached identity. Поточний SC-001 дозволяє коректний нейтральний fallback. Не створювати вигаданий ConnectionManager або читання метрик, polling, backup warning logic.
6. Компактний warning outdated — reusable view із warning tokens: «Резервна копія застаріла» / «Щоб зберегти можливість відновити доступ до всіх домів.» / «Оновити копію». Icon + divider; padding 11 vertical / 10 horizontal, gap 9, body margin 3, кнопка margin 7, padding 6×11; доступна натискна зона, height за content. Показувати тільки за реальною ознакою backup outdated і реальною дією в реалізованому сценарії; якщо їх немає, component preview + задокументувати інтеграційний blocker. Інші warning не обрізати й не змінювати тексти/права. Storage error лишається критичним, не пом'якшувати його довільно.

## 7. ADD UI — збереження Scan lifecycle

- Центрований заголовок «Додати пристрій», нативний Back, без глобального Info. «Пристрої поруч» ScreenTitle. У Scanning поряд із «Пошук SAT-пристроїв…» SAT Loader 30×30, лише `bluetooth.isScanning`. Не змінювати `.task { startScan }`, `stopScan` при виході, повторний запуск, доступність Bluetooth, filter, conflict та connection/metadata validation. Не підміняти реальні S/N. BLE permissions та empty/no Bluetooth стани зберегти.
- Рядок: нейтральний Bluetooth icon у 50×50 контейнері (radius 13), центр між лівим краєм і divider; справа назва за чинною identity, S/N і статус. Shadow/radius зі Style Book. `metadata.isOpenForAdding` + фактичні критерії чинного коду збережені; «Готовий до додавання» має ActiveStatus, інші статуси не підміняти цим текстом. Невалідні/конфліктні/зайняті стани — за чинними правилами; chevron для доступної дії, не робити disabled стан клікабельним. Не змінювати business rules ADD заради макета; розбіжності зі специфікацією винести у звіт.
- «Повторити пошук» — видима, disabled під час isScanning або коли Bluetooth недоступний, нейтральний фон DisabledControl, після успішного завершення/empty SATRed. Ніякого додаткового таймера, forced inactive після scan, зміни BLE timeout (§1). Багато рядків — scroll, кнопка/footer окремо.

## 8. Motion — два окремі нативні компоненти

Не використати GIF, WebView, SMIL-виконання у SVG Asset Catalog або сторонню анімаційну залежність. Реалізуй у SwiftUI з точними контурами. Ресурс має бути доступний без мережі. Підтримати `@Environment(\.accessibilityReduceMotion)`, scene/disappear, скасування активного циклу; декоративна анімація не повинна створювати дубль VoiceOver-статусу. Lifecycle прив'язаний до реального стану, а не до демо-таймерів.

**SATPulse (HOME).** Використай `brand-molecule-traced.svg` як alpha mask SATTeal, над тінню картки, під opaque частинами фото, приблизно 96×96 pt, центр у photo-area. 1.6 s повний цикл — opacity 48% →100%→48%, scale 0.985→1.025→0.985, ease-in-out, фіксований центр. Видимий лише під час foreground refresh/connect; у Reduce Motion статична молекула поки операція активна. При завершенні/помилці/зникненні екрану — зупинка, приховання. Немає «Оновлення…» як видимого тексту; «Підключення…» лишається для активного підключення. Не додавати анімацію пасивному polling. У поточному HOME немає справжнього foreground refresh стану; створити composable state-driven View, показати у previews; підключити тільки на підтверджені наявні state signals (не вважай retrieval підключенням, не запускай BLE заради анімації). Якщо немає signal — явно задокументувати, не фальсифікувати.

**SATLoader (ADD).** `assets/SAT_Loader_v8_Search.svg` — канонічна геометрія. `viewBox=-16 -30 820 820`, pivot `(394,380)` = точний центр viewBox, radius `301.6091676`, stroke 48, SATTeal #12879F. Дві групи: `sat-fixed-anchor` — нерухома; `sat-ring-geometry` — тільки дуги/порожниста мала точка/крапка, rotate 90°→450° за 1.92 s linear. Дуги проходять по центру великої точки анкера, центр не рухається. Для native розділити SVG на два статичні векторні ресурси з **однаковим viewport**, resolve `<use>`; зберегти fill-rule, holes, геометрію, внутрішні transforms. Потім overlay обох і анімувати rotation тільки групи дуг навколо спільного центра. Не обертати всю іконку, не обрізати transparent bounds при імпорті, не підміняти універсальним spinner. У Reduce Motion — зафіксована фаза 90°, текст пошуку залишається. Зупинити цикл коли isScanning false, при виході чи inactive/background; при повторному пошуку активувати знову. Перевір відсутність накопичення задач/таймерів. SwiftUI animation implementation — вибір розробника, не змінювати канонічну форму.

## 9. Ресурси / Asset Catalog

| Файл пакета | Призначення |
|---|---|
| `assets/SAT_Logo.svg` | Контроль I18, існуючий SATLogo не замінювати. |
| `assets/product_thermostat_stub.png` | Погоджений concept stub, прозорий, орієнтація вправо. До справжнього фото; не мапити до невідомого ProductID. |
| `assets/product_wattmeter_stub.png` | Погоджений concept stub, прозорий. |
| `assets/product_boiler.webp` | Котел Chip Pro із сайту; не вигадувати model mapping. |
| `assets/brand_molecule_mask_reference.webp` | Точна alpha-маска еталона 712×698; reference. |
| `assets/brand-molecule-traced.svg` | Погоджений trace Codex (зі звіту Figma), декор/пульс. |
| `assets/footer_texture_reference.webp` | Текстура 1920×359 для маскованого футера. |
| `assets/SAT_Loader_v8_Search.svg` | Канонічна рухома геометрія ADD, джерело для двох нативних груп. |
| `reference/prototype.html` | Візуальний еталон, не runtime. |

Assets і trace включені в ZIP без зміни джерельних байтів. За потреби нативного SVG/WebP → PDF/PNG перевір alpha, aspect ratio, відсутність trim, color profile; зберегти вихідні ресурси/відтворювану конвертацію та provenance. Не повторно генерувати картинки, не малювати нових дуг, не використовувати сторонні фото. Не вбудовувати HTML/ZIP/скриншоти в runtime. Невідомі моделі мають fallback. Звіт — що імпортовано й що реально показується з підтверджених IDs.

## 10. Порядок реалізації й перевірка

1. Аудит поточного коду і resource mapping; план diff за §1. Зберегти I18 branding і всі DEV/SC-001 сценарії. Не робити code refactor, не пов'язаний з UI.
2. Міграція Color Book/Theme + Typography (16 ролей)/Inter + Effects. Застосувати shared tokens до активних екранів; не дублювати дизайн-систему. Після — SETTINGS/ABOUT, глобальна Info, HOME та ADD, motion resources/state binding.
3. Критерії: System/Light/Dark в одному stack, preference persisted, контрастні status/nav/footer; HOME empty/storage-error/list/grid та довгі назви без clipping, усі CTA доступні, фото без фонового квадрата; ADD scanning/found/empty/no Bluetooth/conflict, disabled vs enabled, зупинка лоадера; усі чинні дії, тестові ID та BLE/DDET/DATA/DEV маршрути працюють як раніше; UA/EN/RU та AX5. Не симулювати backup/catalog/метрики/pulse у production. Для компонентів, що не мають живої бізнес-ознаки — окрема preview/fixture, явно вказати обмеження.
4. **Перед автоматичними тестами STOP:** за AGENTS.md запропонуй користувачці конкретний набір і вибір «запустити / пропустити (зберегти ліміт)». Без явного підтвердження не запускати навіть unit, UI, snapshots або автоматичні прогони через субагентів. Пропонований набір: ColorBookTests (Any/Dark ролі й fixed colors), TypographyTests (16 roles/axes/розміри/Dynamic Type), видалення Inter resource, theme persistence, motion geometry і Reduce Motion, regression SC-001 (існуючі unit/UI), 375 pt/393 pt та AX5, Light/Dark. Не змінювати старі assertions поза новим затвердженим контрактом. Build окремо від тестів; не запускати/перезапускати фізичний iPhone без дозволу. Якщо користувачка пропустить тести — завершити реалізацію і чесно описати неперевірене. Не видавати build за UI або BLE test.
5. **Звіт:** `Sat iOS Coding iterations/Iteration-19-Redesign-iOS.md`; artifacts `Sat iOS Coding iterations/Artifacts/Iteration-19/`. Додати source-request MD, перелік diff/компонентів/resources/SHA256, status тестів, builds, screenshots за дозволеним обсягом, відкриті питання (ProductID mapping, живі дані метрик/refresh/backup, About manufacturer/support, scan timeout 12 vs 10, I19-Q01, Figma corrections pending). Зафіксувати реалізовані views vs preview-only, відсутність фальсифікованих бізнес-даних. Оновити покажчик `Sat iOS Coding iterations/README.md`, знімок розробки `Sandbox/Snapshots/Розробка-ітерація-19.md`, посилання у `Sandbox/README.md` та `AGENTS.md` за правилами репозиторію. Не переписувати історичні звіти.
6. Не комітити/пушити до окремої відмашки користувачки; перевір diff і git status, не включати сторонні зміни. Звітувати про відомі обмеження і чекати приймання. Не вважати дизайн повністю закритим: Figma коригувальний пакет ще накопичуємо.
