# Ітерація 19 — Redesign iOS

Дата: 2026-12-23. Статус: реалізація підготовлена локально; збірки успішні, функціональне та візуальне приймання очікує погоджених тестів/перегляду. Commit/push не виконувалися.

## Уточнення після запуску на iPhone — 14:15

Користувачка повідомила про чорний екран і надала screenshot. Причина підтверджена аналізом скомпільованого Assets.car: alpha `"1"` у нових Color Sets компілювалася як 1/255, через що фон, текст і картки були майже прозорими. Імпортер і 27 нових Color Sets виправлені: alpha — десятковий запис з трьома знаками (`"1.000"`), RGB — явний HEX. Після повторної збірки alpha Background/PrimaryText/Surface дорівнює 1 для Any та Dark. Докази: [до](Artifacts/Iteration-19/Compiled-colors-before.json), [після](Artifacts/Iteration-19/Compiled-colors-after.json).

Застосунок оновлений і запущений на Olena’s iPhone з дебаггером для діагностики та застосування виправлення. Це оновлює наведений нижче початковий стан «без встановлення/запуску». Дані дому не видалялися; автоматичні тести не запускалися. Остаточне візуальне підтвердження очікується від користувачки.

## Завдання, джерела та початковий стан

Перенести погоджене оформлення I19 у чинний SwiftUI-застосунок, зберігши SC-001, Debug DEV Console та брендинг I18. [Вхідне завдання](Artifacts/Iteration-19/Source-request.md); [оригінальний пакет і маніфест](Artifacts/Iteration-19/Source-package/SHA256SUMS.txt).

Перед змінами Git був чистим, HEAD `5cbd6599fab577ac3afbd687bb2ceeb933819001`, main. Локальна гілка відстає від origin/main на один коміт документації `9c88c0b`; синхронізація не виконувалася. Checkout/reset/stash/force-push не використовувалися. Сторонніх локальних змін не було.

Прочитані поточні Confluence: Design System v20, Color Book v2, Typography Book v3, Style Book v1, HOME v58, ADD v23, App Navigation v49 та Product Catalog v12. Версії відповідають завданню. Каталог прямо зазначає: `0x0405` — приклад декодування, відповідність виробу не затверджена.

Figma перевірена тільки читанням: огляд 12 пар `425:3274`, HOME List Light `425:3280`, ADD Scanning Light `425:4063`, їхні design context, screenshots та interaction context. При відомих розбіжностях пріоритет надано вхідному iOS MD та локальному HTML-еталону. Не перенесені fake status bar, demo-метрики, Join, обрізані warning та зменшені фото. Figma/Confluence/Android/сайт/HTML-стенд не редагувалися.

## Що реалізовано

| Ділянка | Результат |
| --- | --- |
| Color Book | Три нові фіксовані брендовані кольори й Any/Dark семантичні Color Sets; Background відділений від Surface. Початкові 7 базових HEX та AccentColor не змінені. Fixed white використовується на SATRed CTA й warning button |
| Typography | SATTypography оновлений до 16 ролей I19: Nunito Sans 800, Montserrat 400/500/600; ScaledMetric й явні variable axes збережені; додатковий line spacing додається лише коли цільова висота більша за природну font lineHeight |
| Style Book | Спільний card surface з radius 17 і двома тінями без offset; окремі device/contact/control shadows; нейтральні controls; min touch target 44 pt; висоти за контентом |
| Теми | Єдине enum SATAppearanceMode, ключ appearanceMode; system за замовчуванням і для невідомих значень. Один preferredColorScheme на RootView, один NavigationStack |
| Settings/About | Нативні presentation routes Settings → Theme/About; системний Bluetooth/language settings link збережений. About показує SAT Home та фактичні version/build із Bundle; manufacturer/support = «—» без вигаданих даних |
| Global Info | SATInfoButton та виклики HOME/ADD видалені; попередній загальний опис перенесений у About. Device Details і операційна діагностика збережені |
| HOME | Логотип I18 40 pt, divider/name для наявного дому, Settings справа; довга назва на AX переноситься під шапку. Немає фейкового dropdown для одного дому. Нейтральний List/Grid з тим самим homeDeviceLayout; 2 колонки / 1 на AX, List divider, Grid без divider, чинний tap → DDET/search suggestion |
| ADD | Нативний Back, без Info, геометрія рядка 50×50 Bluetooth + divider + name/S/N/status, minHeight 110; готовність має затверджений ActiveStatus. Scan lifecycle, flags/conflicts/disabled та реальні S/N не змінені |
| Декор | Погоджений trace молекули, маскований footer із 8 alpha stops. Декор не приймає натискання й прихований від accessibility; фон не малює системних індикаторів |
| SATLoader | Два статичні SVG з однаковим viewBox -16 -30 820 820. Anchor нерухомий; тільки ring обертається 90→450° за 1.92 с; pivot відповідає центру viewport (394,380). У production лише під час реального isScanning |
| SATPulse | Той самий alpha trace, 96×96, цикл 1.6 с, opacity 0.48…1, scale 0.985…1.025. У HOME підключений тільки до реальних connectionPhases connecting/preparing, а не cached retrieval |
| Lifecycle/Reduce Motion | TimelineView припиняє оновлення при disappear/inactive/завершенні операції; окремих задач/таймерів немає. Reduce Motion: loader 90°, активний pulse статичний; неактивний pulse прихований |
| Інші екрани | DDET/DATA/Services/DEV отримують нові спільні кольори/шрифти. Технічний monospace залишений; текстовий DATA-ввід 14 pt, HEX-ввід зберігає системний monospace 16 pt. Червоний не використовується як загальний selection tint |

Зміни класу Coordinator обмежені трьома enum Route cases. SavedSATDevice, Home persistence, passport/Owner stubs, BLE/TCP, transport flags, dedup та строки надсилання не змінені. AppIcon, SATLogo, LaunchScreen та Info.plist I18 залишені без diff. Фізичний застосунок не встановлювався й не перезапускався; версія лишається 1.0 (2).

### Реальні дані та preview-only компоненти

`SATProductRegistry` приймає тільки явно переданий словник погоджених повних ProductID. Production registry порожній. Невідомі моделі, включно з `0x0405`, показують чинний fallback «Пристрій SAT»; фото не визначаються з Local Name, S/N чи порядку.

Усі три погоджені фото імпортовані й доступні в isolated #Preview; не призначені випадковим реальним пристроям. `SATMetricView` розділяє metric/unit і форматує число локалізовано, але реальних метрик SC-001 не має — у production їх не додаємо. Backup warning має готовий reusable component лише у preview; справжньої backup outdated ознаки/дії немає. Статичної молекули під idle-photo немає. Foreground refresh source відсутній: refresh-pulse показаний лише у preview, у production працює тільки підтверджений connect signal. Не створено polling, backup logic або ConnectionManager.

## Файли та ресурси

- Оновлені `Views/SATComponents.swift`, `HomeView.swift`, `AddDeviceScreen.swift`, `RootView.swift`, presentation-стилі DDET/DATA/Services/DevConsole; у Coordinator лише маршрути.
- Нові `Views/SATSettingsScreen.swift`, `SATPresentation.swift`, `SATMotion.swift`; target membership доданий через Xcode.
- Нові branded/semantic Color Sets та SATBrandMolecule, SATLoaderAnchor/Ring, SATFooterTexture, SATProductThermostat/Boiler/Wattmeter image sets.
- `Tools/Design/import_i19.py` перевіряє весь маніфест, імпортує джерела й розділяє loader без зміни контурів, holes або внутрішніх transforms. `convert_i19_assets.swift` конвертує тільки погоджені WebP у PNG через macOS ImageIO, без crop/trim чи нових залежностей iOS.
- [Resource provenance](Artifacts/Iteration-19/Resource-provenance.json) містить очікувані/фактичні SHA-256 усіх джерел, hashes похідних ресурсів, loader viewport та контроль незмінного брендингу I18. Усі 12 записів початкового SHA256SUMS збіглися.
- Thermostat PNG: 1073×1466, alpha; Wattmeter PNG: 1272×1236, alpha. Boiler PNG після WebP: 375×840, alpha; footer: 1920×359. Джерельні PNG/SVG не змінювалися, оригінальні WebP збережені в Source-package.
- `Localizable.xcstrings` оновлений стандартним Xcode extraction для нових/видалених UI keys. Старі перекладені записи не переписувалися. Нові українські keys Settings/About та частина попередніх HOME/ADD ще не мають повних EN/RU перекладів; мовне приймання не заявляється.

### Inter

Видалені неактивні `Resources/InterVariable.ttf` і `Resources/Inter-LICENSE.txt`: у target references та UIAppFonts їх не було, Swift-код їх не використовував. Nunito Sans/Montserrat і OFL збережені. `Resources/Typography/SOURCES.md` оновлено для ваг I19. Історичні звіти не змінювалися. У `work/dev-console-preview.html` залишена історична декларація font-family Inter; вона не посилається на видалений файл і не входить у застосунок. HTML-стенд не редагувався.

## Build і тести

| Перевірка | Стан |
| --- | --- |
| Debug Simulator app | Збірка успішна |
| Debug Simulator app + test targets | Компілюються; виконання тестів не запускалось |
| Release Simulator | Збірка успішна |
| Debug iPhone app | Збірка успішна, без встановлення/запуску |
| Unit/UI/snapshot tests I19 | Не запускалися: запропоновано вибір обсягу, явне підтвердження ще не надходило |
| Native screenshots I19 | Не створювалися без дозволу на UI/snapshot прогін; Figma screenshots — джерело, не доказ iOS UI |

Підготовлені RedesignTests для Any/Dark кольорів/fixed colors, theme preference, відсутності Inter, loader/pulse geometry/Reduce Motion, registry fallback. TypographyTests оновлені тільки під затверджені 16 ролей/ваги/розміри; перевірки реєстрації, glyph fallback і Dynamic Type не вимкнені. LogoUITests змінено лише щодо погодженого видалення глобальної Info. Нові RedesignUITests — Theme/About, persistence після relaunch та HOME/ADD Light/Dark/AX5. Попередні BLE/DEV unit-тести не редагувалися. Успішна компіляція цих тестів не означає проходження.

Збірки й логи — у [покажчику артефактів](Artifacts/Iteration-19/README.md). Обмеження: відсутні реальна перевірка теми після relaunch/OS theme change, dark navigation/status/home indicator, live scan/loader, motion timing/lifecycle на пристрої, AX/довгі назви, VoiceOver, повні UA/EN/RU та hardware SC-001 регресія.

## Технічні зіставлення та відкриті питання

- Дві card shadows: нативний Gaussian radius ≈ CSS blur/2, offset 0; spread 1 — розширена на 1 pt shadow shape. Device shadow: native radius 2.5, y=5; contact ellipse blur 3. Візуальний паритет ще потребує дозволеного огляду.
- Для header molecule збережені погоджені source geometry, scale/rotation/pivot/alpha. Native layout виділяє окрему обрізану декоративну смугу 24 pt перед контентом, щоб не малювати поверх системного status/nav UI, Settings та назви. Композиція потребує візуального приймання; Asset Catalog viewport не обрізаний.
- Pulse має плавну cosine ease-in-out інтерполяцію; loader лінійний. Native TimelineView обмежений до 30 fps, без накопичення repeatForever animations або задач. Періоди залишаються 1.6/1.92 с незалежно від frame rate.
- Scan timeout залишається 12 с у BlueManager, у специфікації ADD — до 10 с. Для зміни BLE timer потрібне окреме погодження.
- ProductID → model/image/primaryMetric mapping, live values/availability/foreground refresh, backup state/action та підтверджені manufacturer/support залишаються інтеграційними блокерами.
- I19-Q01 «Приєднатися» не вирішено: у чинному застосунку дії не було, нову не додано.
- Figma corrections pending залишаються відкритими; цей пакет не змінює Figma. Історичне зауваження I18 до max AX header не вважається автоматично закритим без UI-перевірки.

Наступний крок — вибір користувачки щодо тестів або ручний перегляд. Код можна приймати з чітко зафіксованими неперевіреними пунктами; дизайн не оголошується повністю закритим. Перед наступною передачею зміненої збірки embedded підвищити build number за SC-002.
