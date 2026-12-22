# Ітерація 18 — логотип і App Icon iOS

Дата: 2026-12-22. Базовий HEAD `440e74c`, main; робоча папка перед реалізацією була чистою. Старий HEAD `f05673a` у вхідному документі — історична перевірка його авторки. Сторонніх незавершених змін на початку цієї роботи не було.

## Завдання й джерела

Застосувати погоджений знак до HOME, нативної статичної заставки та App Icon. [Вхідне завдання](Artifacts/Iteration-18/Source-request.md) збережене як джерело. [Design System → SAT/Logo](https://sat-systems.atlassian.net/wiki/spaces/SATSystems/pages/196837/Design+System), версія 19, прочитана й підтверджує HOME 40 pt, Splash 120 pt та accessibility-назву SAT Systems. App Icon погоджений окремим вхідним завданням; ця вимога ще не синхронізована з Confluence.

SVG узятий із переданого документа, без перемальовування. SHA-256 точно збігається з оригіналом: `054b92968592dc4dcfd0a6501083396b1868de471408cf0d5adfb0dbd6f1b778`. Figma та Confluence не редагувалися; фактичне оновлення макетів цим завданням не підтверджуємо.

## Реалізація

| Файл | Зміна |
| --- | --- |
| Assets.xcassets/SATLogo.imageset/SATLogo.svg; Contents.json | Точний SVG 50×50, universal / Single Scale, original rendering, Preserve Vector Data |
| Views/SATComponents.swift | Спільний SATBrandLogo(size:), original rendering, aspect fit, accessibility label SAT Systems |
| Views/HomeView.swift | Замінено тільки brand: SATBrandLogo 40×40, satBrandLogo; обидві наявні версії шапки використовують його |
| Resources/LaunchScreen.storyboard | Нативна статична заставка: SATLogo 120×120, aspect fit, centerX/centerY до головного view, SATWhite, без custom class і runtime-логіки |
| Info.plist | UILaunchStoryboardName = LaunchScreen; UIAppFonts збережені |
| SATHomeiOS.xcodeproj/project.pbxproj | Storyboard у Resources app target; автогенерацію UILaunchScreen прибрано в Debug і Release через Xcode build-setting API |
| Assets.xcassets/AppIcon.appiconset | AppIcon-1024.png, один default universal iOS slot; порожні dark/tinted slots замінені supported single primary configuration |
| Tools/Branding/render_app_icon.swift | Відтворюване створення App Icon тим самим SVG через нативний macOS NSImage/Core Graphics; не входить у код iOS, нових залежностей немає |
| SATHomeiOSTests/BrandLogoTests.swift | Оригінальні кольори/прозорість/розміри, скомпільована заставка, ізольовані HOME empty/list/grid/storage-error snapshots |
| SATHomeiOSUITests/LogoUITests.swift | Один accessibility image SAT Systems 40×40, збережені кнопки, навігація, системна іконка |

App Icon: 1024×1024 px, RGB без alpha, sRGB IEC61966-2.1, непрозорий білий фон, без ручного iOS-скруглення. Чорна форма, білий `#FEFEFE` і червоний `#E31E24` залишені як в оригіналі. SATRed із Color Book до логотипа не застосовується. Власних dark/tinted зображень не створено.

SATStyle.icon не використовується для бренду; його template-mask механізм не змінений. SATProductPlaceholder з написом SAT залишений без змін. Info, Settings, Dev Console, їхні labels/test IDs, кнопки, picker, навігація, Coordinator, BLE/TCP, локалізації й ідентифікатори пакета не змінені. Inter не видалявся. HOME залишається першим робочим екраном, немає SplashView, таймера чи штучної затримки старту.

## Перевірки

Наведені тестові прогони почалися до нового правила користувачки про обов'язкове підтвердження. Після уточнення нові тести не запускалися; уже активний UI-прогін завершився. Правило збережене в AGENTS.md і README звітів та поширюється на субагентів.

| Перевірка | Результат |
| --- | --- |
| Debug Simulator: Asset Catalog, storyboard, app + test targets | Успішна збірка |
| Нові BrandLogoTests | 3/3 пройдено: 40/120 pt не залежать від Dynamic Type; три оригінальні кольори й прозорі кути збережені навіть під стороннім tint; заставка має один image view 120×120 і нульові center constraints |
| Попередні unit-тести | 42/42 пройдено, без зміни їхнього коду |
| iPhone 16 UI | 6 пройдено: HOME standard/AX5, 2 попередні UI та 2 попередні typography UK; системний пошук не експонував поле — відповідний тест пропущений після кадру Home Screen |
| iPhone SE 3 UI | 2 пройдено: HOME standard/AX5; системний пошук не експонував поле — відповідний тест пропущений |
| Asset Catalog metadata | SATLogo збережений як Vector; Preserved Vector Representation = true. AppIcon: 1024×1024, srgb, Opaque = true |
| Нативна заставка | Скомпільований storyboard відрендерено для 375×667 і 393×852; 120×120 по центру, білий фон. Це перегляд реального launch resource, а не запис природного cold start |

Фінальні app-only збірки Release Simulator та Debug iPhone успішні (12:19:22 / 12:19:27), без запуску тестів. В обох перевірені UILaunchStoryboardName, відсутність конфліктного UILaunchScreen, наявність LaunchScreen.storyboardc, UIAppFonts та іконкових ресурсів. Активну схему повернуто до SATHomeiOS-Debug / Olena’s iPhone; встановлення й запуск на телефоні не виконувалися.

Під час перевірки центрування врахована прив'язка UIKit до піксельної сітки: відхилення 0.1667 pt на @3x не змінює нульові center constraints. Перевірка допускає не більше одного фізичного пікселя. Початкове надмірно суворе тестове припущення виправлене; storyboard не зміщувався заради тесту.

## Артефакти

- [Покажчик UI-перевірок](Artifacts/Iteration-18/README.md).
- [Compiled Launch Screen, 393 pt](Artifacts/Iteration-18/Components/LaunchStoryboard-393pt.png), [375 pt](Artifacts/Iteration-18/Components/LaunchStoryboard-375pt.png).
- [HOME empty, 375 pt](Artifacts/Iteration-18/Components/HOME-empty-375pt-standard.png), [максимальний текст](Artifacts/Iteration-18/Components/HOME-empty-375pt-AX5.png).
- [Saved list](Artifacts/Iteration-18/Components/HOME-saved-list-393pt-standard.png), [saved grid](Artifacts/Iteration-18/Components/HOME-saved-grid-375pt-standard.png), [storage error / AX5](Artifacts/Iteration-18/Components/HOME-storage-error-393pt-AX5.png).
- [Ресурси збірок](Artifacts/Iteration-18/Resource-checks.json), [compiled catalog metadata](Artifacts/Iteration-18/Asset-catalog-checks.json).

Components містить 22 PNG: 16 наявних HOME states у двох ширинах і двох масштабах; 4 рендери знака 40/120; 2 скомпільованої заставки. HOME snapshots використовують окремі UserDefaults suites; дані користувачки не змінюються. Це не нові production-заглушки.

## Обмеження й наступний крок

Природний момент cold-start заставки не зафіксований: тривалість визначає iOS. Візуально перевірений саме скомпільований storyboard; штучної затримки для знімка немає. Home Screen App Icon і стандартний HOME візуально перевірені на обох симуляторах. Системний пошук/App Library і dark/tinted вигляд App Icon повністю не підтверджені; додаткові перевірки — тільки після дозволу користувачки.

На максимальному AX UI-скриншоти не показують верхній рядок логотипа/налаштувань, хоча accessibility hierarchy містить елементи у видимих координатах і assertions одного image 40×40 проходять. Причина не встановлена: не видаємо це за доведену помилку знімання або повний візуальний PASS. Компонентні snapshots показують бренд у всіх HOME states; вони не підміняють цю реальну UI-перевірку. Повторні прогони після нового правила не виконувалися. Це відкритий пункт для погодженого ручного перегляду або тесту.

Фізичний застосунок не встановлювали й не перезапускали. Наступний крок — користувацький перегляд; перед подальшими тестами запропонувати запуск або пропуск. Перед передачею наступної зміненої збірки embedded підвищити build number за SC-002. Зміни цього пакета залишаються локальними; commit і push не виконувалися.
