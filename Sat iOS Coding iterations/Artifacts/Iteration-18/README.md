# Ітерація 18 — докази UI-перевірки логотипа

Дата: 2026-12-22. Debug, iOS Simulator 26.3.1. Фізичний телефон не перезапускали. Джерело — новий `SATHomeiOSUITests/LogoUITests.swift`; існуючі тести й код застосунку під час цієї UI-перевірки не змінювалися.

**Після вказівки користувачки не запускати тести без явного підтвердження нові прогони й взаємодії не виконувалися.** На момент отримання вказівки останній уже запущений прогін SE завершився; нижче збережені тільки його наявні результати й вкладення.

## Результати вже виконаних прогонів

| Симулятор | Прогін | Пройшли | Пропущені | Помилки |
| --- | --- | --- | --- | --- |
| iPhone 16, 393 × 852 pt | 2 Logo HOME + 2 наявних UI smoke + 2 Typography UK | 6 | 1 AppIcon/Search | 0 |
| iPhone SE 3, 375 × 667 pt | 2 Logo HOME | 2 | 1 AppIcon/Search | 0 |

Обидва HOME-тести перевіряють стандартний `UICTContentSizeCategoryL` і найбільший `UICTContentSizeCategoryAccessibilityXXXL` (Accessibility 5), маршрут HOME → ADD → HOME, одну image з identifier `satBrandLogo`, accessibility label `SAT Systems`, frame 40 × 40 pt до й після повернення. Перевіряються незмінені labels/identifiers кнопок налаштувань, інформації та Dev console.

Home Screen частина AppIcon-тесту виконана: іконку знайдено, її графічне оформлення видно на обох пристроях. Увесь тест позначений skipped, оскільки подальша Search-частина не знайшла SearchField у запиті SpringBoard. На кадрі Search видно системну підказку першого запуску клавіатури; вміст пошуку й App Library не перевірені. Пропущений тест не зарахований як успішний.

## Скриншоти

Для кожного PNG поруч є `*-hierarchy.txt`. Усі 18 PNG — оригінальні експортовані вкладення вже завершених тестів.

| Стан | iPhone 16 | iPhone SE 3 |
| --- | --- | --- |
| HOME, стандартний текст | [PNG](iPhone16/I18-standard-HOME.png) | [PNG](iPhoneSE3/I18-standard-HOME.png) |
| ADD, стандартний текст | [PNG](iPhone16/I18-standard-ADD.png) | [PNG](iPhoneSE3/I18-standard-ADD.png) |
| HOME після повернення | [PNG](iPhone16/I18-standard-HOME-returned.png) | [PNG](iPhoneSE3/I18-standard-HOME-returned.png) |
| HOME, найбільший текст — див. обмеження нижче | [PNG](iPhone16/I18-maximum-AX5-HOME.png) | [PNG](iPhoneSE3/I18-maximum-AX5-HOME.png) |
| ADD, найбільший текст | [PNG](iPhone16/I18-maximum-AX5-ADD.png) | [PNG](iPhoneSE3/I18-maximum-AX5-ADD.png) |
| HOME після повернення, найбільший текст | [PNG](iPhone16/I18-maximum-AX5-HOME-returned.png) | [PNG](iPhoneSE3/I18-maximum-AX5-HOME-returned.png) |
| Системна AppIcon на Home Screen | [PNG](iPhone16/I18-System-AppIcon.png) | [PNG](iPhoneSE3/I18-System-AppIcon.png) |
| Search — не перевірено | [PNG](iPhone16/I18-System-Search-unavailable.png) | [PNG](iPhoneSE3/I18-System-Search-unavailable.png) |

## Висновки та обмеження

- Стандартний HOME: логотип відображається без спотворення; кнопки й переходи працюють. На системному Home Screen оновлена іконка видима й відповідає локальному PNG.
- **Максимальний Dynamic Type: assertions і accessibility hierarchy підтверджують одну image 40 × 40 pt, але збережені HOME-кадри не показують верхній рядок логотипа/налаштувань, хоча ієрархія містить їх у видимих координатах.** Це розходження між screenshot та hierarchy не досліджено додатковим прогоном після заборони тестів. Повний візуальний PASS для цього стану не заявляємо; причину без подальшої перевірки не визначаємо.
- Нативний Launch Screen 120 × 120 по центру не вдалося зафіксувати окремим runtime-кадром. Штучних затримок і власного splash-екрана не додавали. Структурні/ресурсні unit-перевірки батьківського завдання не є runtime-скриншотом стартового екрана.
- Search/App Library, фізичний iPhone та апаратні BLE-сценарії залишилися неперевіреними.
- Device Interaction API недоступний для встановлених runtime 26.3.1 (потрібен Simulator 27+); використано XCUIAutomation. Interaction session не створена.

## Локальні результати Xcode

Спільний каталог:

`/var/folders/c5/y1c65pds6_q8x8085cs85hnm0000gn/T/ActionArtifacts/90E48EE5-C429-4A0B-8682-FA54EA0C60D6/RunSomeTests/`

| Симулятор | xcresult у цьому каталозі |
| --- | --- |
| iPhone 16, 6 passed / 1 skipped | `Test-SATHomeiOS-Debug-2026.12.22_12-14-56-+0200.xcresult` |
| iPhone SE 3, 2 passed / 1 skipped | `Test-SATHomeiOS-Debug-2026.12.22_12-17-07-+0200.xcresult` |

Експорт наявних вкладень: `/tmp/sat-i18-ui-16/`, `/tmp/sat-i18-ui-SE/`. У репозиторії збережено лише PNG/ієрархії логотипа I18; додаткові I17/smoke-вкладення залишені в xcresult.
