# Typography I17 — докази перевірки UI

Дата: 2026-12-21. Debug, iOS Simulator 26.3.1. Фізичний iPhone не перезапускали.

`TypographyUITests.swift`: HOME → ADD → HOME → Dev console, кнопки, порожній журнал і валідація порожнього токена без увімкнення LAN-сервера. Скріншоти — оригінальні вкладення XCUIAutomation; поруч із кожним PNG збережена accessibility hierarchy у `*-hierarchy.txt`.

## Матриця

| Симулятор | Масштаби | Мови запуску | Результат початкової матриці |
| --- | --- | --- | --- |
| iPhone 16, 393 × 852 pt | Large; Accessibility XXXL | uk, en, ru | 6/6 typography + 2/2 наявних UI smoke |
| iPhone SE 3, 375 × 667 pt | Large; Accessibility XXXL | uk, en, ru | 6/6 typography |

Після адаптації заголовків HOME/DEV і стилю статусу ADD фінальний український Accessibility XXXL прогін повторено на обох пристроях: 1/1 + 1/1. Ці повтори не є додатковими унікальними сценаріями. Імена файлів `AX3` означають аргумент `UICTContentSizeCategoryAccessibilityXXXL`, тобто **максимальний рівень Accessibility 5**, а не третій рівень accessibility. `standard` — `UICTContentSizeCategoryL`.

Збережено 26 українських скріншотів: стандартний масштаб — початкова матриця; `AX3` — фінальні прогони з оновленим компонуванням. Англійські й російські прогони залишаються у відповідних xcresult. У нових українських ключах HOME/ADD/DEV уже до цієї зміни немає перекладів, тому запуск з en/ru не означає, що весь текст реально перекладений. Каталог локалізації не змінювали.

## Основні знімки

| Стан | iPhone 16 | iPhone SE 3 |
| --- | --- | --- |
| HOME, стандартний текст | [PNG](iPhone16/I17-uk-standard-HOME-top.png) | [PNG](iPhoneSE3/I17-uk-standard-HOME-top.png) |
| ADD, стандартний текст | [PNG](iPhone16/I17-uk-standard-ADD-top.png) | [PNG](iPhoneSE3/I17-uk-standard-ADD-top.png) |
| DEV, стандартний текст | [PNG](iPhone16/I17-uk-standard-DEV-top.png) | [PNG](iPhoneSE3/I17-uk-standard-DEV-top.png) |
| HOME, найбільший текст, верх | [PNG](iPhone16/I17-uk-AX3-HOME-top.png) | [PNG](iPhoneSE3/I17-uk-AX3-HOME-top.png) |
| HOME, кінець абзацу доступний прокручуванням | [PNG](iPhone16/I17-uk-AX3-HOME-paragraph-end.png) | [PNG](iPhoneSE3/I17-uk-AX3-HOME-paragraph-end.png) |
| ADD, найбільший текст | [PNG](iPhone16/I17-uk-AX3-ADD-top.png) | [PNG](iPhoneSE3/I17-uk-AX3-ADD-top.png) |
| DEV, найбільший текст, верх | [PNG](iPhone16/I17-uk-AX3-DEV-top.png) | [PNG](iPhoneSE3/I17-uk-AX3-DEV-top.png) |
| DEV, кнопка після прокручування | [PNG](iPhone16/I17-uk-AX3-DEV-button.png) | [PNG](iPhoneSE3/I17-uk-AX3-DEV-button.png) |
| DEV, порожній журнал | [PNG](iPhone16/I17-uk-AX3-DEV-journal.png) | [PNG](iPhoneSE3/I17-uk-AX3-DEV-journal.png) |

## Висновки й межі

- На стандартному масштабі HOME/ADD/DEV читабельні; кнопки доступні, переходи працюють.
- На найбільшому масштабі текст переноситься, кнопки HOME залишаються доступними. Кінець абзацу HOME перевірений окремим assertion: нижня межа тексту після прокручування розміщується над фіксованими діями.
- Виявлене небажане розбиття `console` і `Керування` посеред слова усунуте: DEV-кнопка отримала власний рядок, заголовок консолі з DEBUG-бейджем стає вертикальним.
- Прокручений вміст може виходити за верхню/нижню межу видимої області; це не обрізання фіксованою висотою тексту. Зокрема на SE у `DEV-button` великий жест прокрутив верхню частину кнопки під навігацію. Перехід і валідація перевірені; цей кадр не є доказом одночасної видимості всієї кнопки. На iPhone 16 вся кнопка зафіксована.
- DDET/DATA зі справжнім пристроєм, пошук/готове з’єднання, передавання/отримання, перепідключення та інші апаратні стани цим UI-прогоном не перевіряли. Вигадані пристрої не підставляли.
- Device Interaction API недоступний для встановлених runtime 26.3.1 (потрібен Simulator 27+); використано XCUIAutomation. Жодної interaction session не створено.

## Результати Xcode

Префікс локального каталогу результатів:

`/var/folders/c5/y1c65pds6_q8x8085cs85hnm0000gn/T/ActionArtifacts/90E48EE5-C429-4A0B-8682-FA54EA0C60D6/RunSomeTests/`

| Прогін | xcresult у цьому каталозі |
| --- | --- |
| iPhone 16, 8 тестів початкової матриці | `Test-SATHomeiOS-Debug-2026.12.21_20-34-32-+0200.xcresult` |
| iPhone SE 3, 6 тестів початкової матриці | `Test-SATHomeiOS-Debug-2026.12.21_20-37-01-+0200.xcresult` |
| Фінальний iPhone SE 3, український максимальний текст | `Test-SATHomeiOS-Debug-2026.12.21_20-43-14-+0200.xcresult` |
| Фінальний iPhone 16, український максимальний текст | `Test-SATHomeiOS-Debug-2026.12.21_20-44-09-+0200.xcresult` |

Експорт фінальних вкладень: `/tmp/sat-i17-ui-SE-complete/` та `/tmp/sat-i17-ui-16-complete/`. У репозиторій скопійовано лише обрані PNG й текстові ієрархії; тимчасові xcresult не додаються.
# Компонентні перевірки й фінальні збірки

Додатково `Components/` містить 18 PNG зі Swift Testing: 12 збереженого HOME (375/393 pt, List/Grid, Large/Accessibility5, включно з нижніми картками після прокручування), 4 обох типів кнопок (enabled/disabled × Large/Accessibility5), 2 DDET identity card. HOME використовує окремий UserDefaults suite й UIHostingController; identity/buttons — ImageRenderer. Це не наскрізні DDET/DATA або onboarding на залізяці.

Візуально перевірені фінальні переноси довгої назви дому, картки List/Grid, назви пристроїв, серійний номер UInt32.max, обидва типи кнопок і їхні неактивні стани. List на accessibility-розмірах показує назву під зображенням/стрілкою, щоб не розбивати слово посередині.

Джерела в директорії `/var/folders/c5/y1c65pds6_q8x8085cs85hnm0000gn/T/ActionArtifacts/90E48EE5-C429-4A0B-8682-FA54EA0C60D6/`:

| Перевірка | Файл |
| --- | --- |
| Повний unit, 31/31 записів | RunSomeTests/Test-SATHomeiOS-Debug-2026.12.21_20-45-41-+0200.xcresult |
| TypographyTests, 7/7 | RunSomeTests/Test-SATHomeiOS-Debug-2026.12.21_20-47-47-+0200.xcresult |
| Фінальний saved HOME, 1/1; експорт 12 PNG | RunSomeTests/Test-SATHomeiOS-Debug-2026.12.21_20-50-07-+0200.xcresult |
| Фінальний Release Simulator build | BuildProject/BuildProject-Log-20261221-205042.txt |
| Фінальний Debug iPhone app build | BuildProject/BuildProject-Log-20261221-205054.txt |

Логи в T — тимчасові; PNG і сценарії перевірок збережені в репозиторії. Обидва фінальні app bundles містять TTF/OFL і правильні UIAppFonts. Активну схему повернуто до SATHomeiOS-Debug / Olena’s iPhone. Встановлення й запуск на фізичному телефоні в цій ітерації не виконувалися.
